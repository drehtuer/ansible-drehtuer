# Design

## Context

After `add-postgresql`, `carcosa` runs PostgreSQL and MariaDB side by side. MariaDB's remaining users are Nextcloud (database `cloud.mysql.nextcloud.database`, account `cloud.mysql.nextcloud.user`) and the mysqld exporter.

`roles/cloud` talks to MariaDB through `ansible.mariadb` in three places:
- creating the account;
- the pre-upgrade dump;
- the gpoddersync widening, which relies on MariaDB turning an oversized unique index into a hash index.

`roles/backup` dumps MariaDB with a root credential file. `requirements.yml` holds `ansible.mariadb` for the MariaDB modules.

The motivation is in `proposal.md`; the target behaviour is in the spec deltas.

## Goals / Non-Goals

**Goals:**
- Nextcloud on PostgreSQL with every row kept, including gpoddersync episode actions longer than 500 characters.
- MariaDB, its exporter, its dump path and `ansible.mariadb` removed afterwards.
- A conversion rehearsed on `yuggoth` with real data before `carcosa` sees it.

**Non-Goals:**
- Rewriting gpoddersync. The widening and the index replacement keep its data intact without touching its code.
- Changing Nextcloud's Redis use, caching or file layout.
- Tuning PostgreSQL for Nextcloud beyond what the rehearsal shows is needed.

## Decisions

### Convert with `occ db:convert-type`, run by hand

Nextcloud's own converter creates the target schema from each app's migrations, copies the data in chunks and switches `config.php`. It understands Nextcloud's schema (prefixes, app tables, sequences) better than a generic `pgloader` run would.

It runs once, in a maintenance window, from `convert-to-postgresql.sh` beside this file, which wraps it in the steps below. Ansible does not run it: it is a one-time migration, not convergent state.

The password never appears in `ps` or shell history. The script reads it from the environment (`NC_PG_PASSWORD`) or prompts with `read -s`, and hands it to `occ` on stdin, which `db:convert-type` reads when `--password` is absent. It reads all of stdin untrimmed, so the script sends it with `printf '%s'`: a trailing newline becomes part of the password (trap 1 below).

The alternative, `pgloader` straight from MariaDB, would have to reproduce Nextcloud's PostgreSQL types and sequences by hand.

### Keep gpoddersync's long rows by moving them aside around the conversion

`db:convert-type` creates `gpodder_episode_action` from gpoddersync's own migration, at `VARCHAR(500)`. Copying a 516–612-character row into it fails with "value too long", which aborts the conversion. The procedure, inside the same maintenance window:

1. On MariaDB, copy the rows where any of `podcast`, `episode` or `guid` is longer than 500 characters to a side table, `nc_pgsql_gpodder_long`, next to the source. The fresh MariaDB dump taken just before holds them as well; no separate export is needed.
2. Delete those rows from the source table.
3. Run `occ db:convert-type --no-interaction --all-apps pgsql <user> 127.0.0.1 <database>` (the extra flag and the workarounds around it: "Conversion traps" below).
4. In PostgreSQL, widen the three columns to `VARCHAR(1000)`.
5. Insert the set-aside rows, keeping their ids, then move the table's id sequence past the highest id (`setval`). The rows are copied by a short Python step (`MySQLdb` to `psycopg2`, both already on the host for Ansible's modules), so no value goes through a text format and its escaping.
6. Compare row counts, for every table, between MariaDB (gpoddersync's table: the count before step 2) and PostgreSQL.
7. Run `occ db:add-missing-indices` once maintenance mode is off.

The md5 index replacement is left to the next run of `playbooks/cloud.yml`. The re-inserted values are at most 697 characters of ASCII, far inside gpoddersync's own btree index.

Two alternatives were rejected:
- **Editing gpoddersync's migration to 1000 before the conversion.** It changes a signed app's code: an integrity warning until the next app update, and a change that has to be remembered.
- **Dropping the long rows.** That is the data loss the widening exists to prevent.

### Widen with a plain `ALTER`, and index an md5 of each widened column

On PostgreSQL, raising a `VARCHAR` length is a metadata-only `ALTER TABLE ... ALTER COLUMN ... TYPE varchar(1000)`. The role passes each column's current collation explicitly, because `ALTER COLUMN TYPE` would otherwise reset it to the default.

A btree index entry is limited to about 2.7 kB. Today's long values are around 600 bytes, so gpoddersync's own unique index would work in practice. The role still replaces each of gpoddersync's unique indexes over a widened column with a unique index on `md5(<column>)` for the widened columns, keeping the other columns as they are. That removes the limit entirely and keeps uniqueness over the whole value, as MariaDB's hash index does today.

The replacement:
- keeps the error class: a duplicate is still a unique violation (SQLSTATE 23505), which gpoddersync catches and turns into an update;
- is re-asserted on every run, like the widening, because an app update can recreate the original index;
- keeps the original index's name. The new index is built under a temporary name, the original dropped and the new one renamed, in one transaction, so there is never a moment without a unique index, and gpoddersync's migrations, which look an index up by name, do not add the original back.

The role reads the index definitions from `pg_indexes`, also in check mode, rather than hard-coding gpoddersync's index names. An index already over `md5(...)` reads back as `md5((episode)::text)`, which is not a bare column name, so a converged host runs nothing.

Keeping gpoddersync's btree index was the alternative: no index work, but a hard failure for any value above about 2.7 kB.

### Dumps as the `postgres` system user

The pre-upgrade dump in `roles/cloud` and the nightly dump in `roles/backup` both run `pg_dump --format=custom` as the system user `postgres` over the socket, through `peer`.

No database password is needed for dumps any more. That removes the reason the MariaDB dump had to authenticate as Nextcloud's account rather than root. It also removes `backup.mysql.defaults_file` and `backup.mysql.login_password`.

### Inventory keys follow the database

`cloud.mysql.nextcloud.*` becomes `cloud.postgresql.nextcloud.*` in the role defaults, the argument spec and every inventory copy. The password stays vaulted per environment.

The MariaDB keys (`database.mysql.*`, `backup.mysql.*`, `monitoring.exporters.mysqld.*`) are removed in the last phase, not renamed.

### Removal in a separate, later run

MariaDB is removed only after the converted instance has run for a while and a nightly backup has restored from the PostgreSQL dumps.

Until then, rolling back means pointing `config.php` back at MariaDB. That loses whatever was written since the switch, so rollback is only realistic within the maintenance window.

### `migrate-mysql-modules-to-ansible-mariadb` is deleted, not archived

Its goal (moving off the `community.mysql` 4.3.0 pin onto `ansible.mariadb`) disappears with MariaDB. If this change lands first and that one is still open, its change directory is deleted. Once it has been archived, removing `ansible.mariadb` from `requirements.yml` is all that is left of it.

## Conversion traps found in the rehearsal

The rehearsal on `yuggoth` (Nextcloud 35.0.4, PostgreSQL 18.7, MariaDB data from carcosa's backup of 2026-12-22) ran the procedure above as first written and failed five times before it went through. Each failure and its fix is in `convert-to-postgresql.sh`:

1. **The password from stdin keeps its newline.** `db:convert-type` reads all of stdin and does not trim it, so `echo`ing the password in fails authentication. Fix: `printf '%s'`.
2. **The converter asks "Continue with the conversion?"** whenever MariaDB holds tables no app's schema names. Production has 25: the set-aside table plus leftovers of removed apps (`analytics`, `memories`, the old AppAPI `ex_*` tables, `files_archive`, `oc_episodes`/`oc_shows`). With the password on stdin, the question reads end-of-file and answers no. Fix: `--no-interaction`, which answers yes. Those tables stay in MariaDB and in the dump; nothing in Nextcloud reads them.
3. **Foreign keys.** The converter copies tables in alphabetical order, and the Mail app's `oc_mail_accounts` references `oc_mail_mailboxes`, which comes later. The first account row fails with SQLSTATE 23503. Fix: `ALTER ROLE <user> SET session_replication_role = replica` (as `postgres`) for the length of the run, which skips the triggers that enforce foreign keys, and `RESET` after.
4. **Sequences without a column.** After copying, `PgSqlTools::resynchronizeDatabaseSequences` finds each sequence's column through its `nextval(...)` default. Four core tables (`oc_jobs`, `oc_previews`, `oc_preview_locations`, `oc_preview_versions`) now take ids made in PHP: their migrations drop the default but leave the sequence. The lookup finds nothing, and the converter fails at its very last step with `SELECT setval('oc_jobs_id_seq', (SELECT MAX() FROM ))`, after copying everything and before writing `config.php`. Fix: for the length of the run, a one-line guard in `lib/private/DB/PgSqlTools.php` skips a sequence no column uses. The file is put back byte for byte right after (`cmp`), so the integrity check never sees it. This is an upstream bug and worth reporting; a release that fixes it makes the guard a no-op (the script only adds it when it is missing, and refuses a file it does not recognise).
5. **`--clear-schema` cannot clear.** After a failed attempt, the converter's own `--clear-schema` drops table by table without `CASCADE` and stops at the first foreign key. Fix: `DROP OWNED BY <user>` as `postgres` before each attempt. Everything in that database belongs to Nextcloud's account, and the script has already refused a host that runs on PostgreSQL.

Three more findings that are not failures:

- **`oc_migrations` differs, as it should.** The converter fills it by running today's migrations instead of copying it. MariaDB's has 60 more rows: migrations of removed apps and ones upstream has since deleted. The script checks that PostgreSQL's is a subset of MariaDB's, and that every other table's row count matches.
- **Seven of the Mail app's optional indices are missing afterwards.** The converter's schema comes from migrations, and those indices come from `db:add-missing-indices`. The admin overview reports them until that runs. It has to run after maintenance mode is off, because apps register their indices only when they are loaded.
- **The converter turns maintenance mode off itself**, on success and on failure. The script turns it straight back on until the gpoddersync rows are in. There is a window of well under a second in which Nextcloud answers on PostgreSQL without the long rows.

A failure anywhere from step 4 on undoes the script's own changes: `PgSqlTools.php` and the account setting restored, the set-aside rows back in MariaDB, maintenance mode on. `config.php` is only rewritten by a converter that succeeded.

## Production switch

On `carcosa`, 2026-12-22, Nextcloud was in maintenance mode for 260 s (rehearsal: about 105 s), almost all of it in the converter. Results are in tasks.md 4.1 and 4.2.

**Do not pass the password through Ansible's `environment:`.** Ansible prefixes the `sudo` command line with the variables, and sudo logs that line to the journal in full. Run the script in a shell on the host and let it prompt (`read -s`), or pass the secret as a module argument under `no_log`. That is how the follow-up rotation set it: `postgresql_user` plus `lineinfile` on `config.php`. `roles/cloud`'s fresh-install path (`occ maintenance:install --database-pass ...`) also puts the password on a command line, visible in `ps` for the length of the install. That is a smaller exposure, but the same kind.

## Rehearsal results

On `yuggoth` (4 vCPUs, 4 GiB) with carcosa's database: 239 MariaDB tables, 214 converted, 360 672 rows in `oc_job_runs` and 151 152 in `oc_filecache` the largest, a 21 MB compressed dump. gpoddersync: 3668 episode actions, 438 of them over 500 characters (up to 697).

| Step | Run 1 | Run 2 |
|---|---|---|
| preconditions | 1.2 s | 2.5 s |
| maintenance on, notify_push stopped | 0.3 s | 0.4 s |
| MariaDB dump + config copy | 3.2 s | 2.0 s |
| gpoddersync rows set aside | 0.2 s | 0.2 s |
| `occ db:convert-type` | 107.4 s | 100.0 s |
| widen, re-insert, row counts of every table | 0.3 s | 0.3 s |
| notify_push started, maintenance off | 0.3 s | 0.4 s |
| **Nextcloud in maintenance mode** | **111.5 s** | **103.3 s** |
| `db:add-missing-indices` (in service) | - | 1.9 s |

A third, failed run took 141.6 s for the converter alone. Plan the window at 10 minutes: under two minutes of conversion, the `playbooks/cloud.yml` run afterwards (76 s on the lab, the md5 index replacement its only change), and margin.

After the conversion, on `yuggoth`:
- `occ status`: 35.0.4, `dbtype` `pgsql`; the admin overview (`occ setupchecks`) shows no database warning once `db:add-missing-indices` has run, and `db:add-missing-indices`, `db:add-missing-columns` and `db:add-missing-primary-keys` then find nothing. The md5 indexes are not something either of them wants to change. Two warnings remain, both carried over with production's data and unrelated to the database: the code integrity check (three PNGs of the Tasks app) and one log entry about `oc_audioplayer_playlist_tracks` having no primary key.
- `playbooks/cloud.yml` replaced both gpoddersync unique indexes and was idempotent on the next run (`changed=0`); `invoke check-drift` reported no change.
- Through gpoddersync's API: a 600-character episode URL stored, and storing it again updated the row; a 1000-character URL of three-byte characters (2952 bytes, past the btree limit) the same.
- A gpoddersync unique index recreated by hand was replaced on the next run, under its own name.
- `notify_push`: `occ notify_push:setup` passes every self-test step, "push server can load mount info from database" included, and a websocket client logged in as a test user received `notify_file` 0.84 s after a WebDAV upload. A desktop client could not be tried on the lab.
- The pre-upgrade dump step (no release newer than the pin exists, so on its own): `nextcloud-35.0.4-to-35.0.4.dump`, 22 MB, root `0600` in a `0700` directory, `pg_restore --list` reads 214 tables of data, 3 s.

## Risks / Trade-offs

- **[Risk]** The conversion takes longer than expected and Nextcloud stays in maintenance mode. → Time the rehearsal on `yuggoth` with production-sized data, and plan the window from that figure with a margin.
- **[Risk]** An app other than gpoddersync also stores values longer than its own migration's columns (a local widening nobody remembers). → The rehearsal runs the full `--all-apps` conversion against a copy of production. Any "value too long" error shows up there first and gets the same set-aside treatment.
- **[Risk]** Doctrine or `occ db:add-missing-indices` complains about the md5 index replacing gpoddersync's. → Check the admin overview and `occ db:add-missing-indices` output after the rehearsal. If either insists on recreating the original index, the role still replaces it on every run, and the finding goes into the spec as a trap.
- **[Risk]** The backup's maintenance window grows, because `pg_dump` of Nextcloud may be slower than `mariadb-dump --single-transaction`. → Measure it during the rehearsal. "Maintenance mode around the dump only" stays as it is.
- **[Trade-off]** Rolling back after the window loses writes. → MariaDB is removed only after a restore test from the PostgreSQL dumps, and the last MariaDB dumps stay in restic until retention prunes them.
- **[Ordering]**
  - The MODIFIED blocks for `database`, `backup` and `monitoring` assume the text `add-postgresql` leaves behind, so `add-postgresql` must be archived first.
  - `self-host-renovate` also modifies "Renovate watches every pin". Whichever of the two is archived second has to re-copy that block from the then-current spec.

## Migration Plan

1. **Prerequisites:** `add-postgresql` verified on `carcosa`, `rehearse-backup-restore` done.
2. **Phase 1 (role, no switch).** `roles/cloud` creates the PostgreSQL database and account next to the MariaDB ones, and the PostgreSQL-capable tasks (widening, index, dump) are guarded by `config.php`'s `dbtype`. Deploy to `yuggoth` and `carcosa`. Nextcloud keeps running on MariaDB.
3. **Phase 2 (rehearsal).** Restore production data on `yuggoth` from the backup, then run the conversion procedure above. Time it, check the admin overview and the gpoddersync row counts, and sync a client.
4. **Phase 3 (switch on `carcosa`, maintenance window).**
   1. Copy `convert-to-postgresql.sh` to the host and run it as root, with the password of `cloud.postgresql.nextcloud.user` in `NC_PG_PASSWORD` or typed at its prompt. It takes maintenance mode on, dumps, sets the long rows aside, converts, widens, re-inserts, compares every table, takes maintenance mode off and adds the missing indices.
   2. Run `playbooks/cloud.yml` (`--hosts=production`), which replaces gpoddersync's unique indexes.
   3. Check the admin overview and client sync.
5. **Phase 4 (later run).** After at least one nightly backup on PostgreSQL has restored on `yuggoth`, deploy the MariaDB removal: `playbooks/database.yml`, `playbooks/backup.yml`, `playbooks/monitoring.yml`, `playbooks/cloud.yml`. Then purge `mariadb-server`, `mariadb-client` and `prometheus-mysqld-exporter`, and remove `/var/lib/mysql` only after a final MariaDB dump has been taken and kept outside the host.

**Rollback:**
- Before phase 4: maintenance mode on, put the set-aside rows back (`INSERT INTO oc_gpodder_episode_action SELECT * FROM nc_pgsql_gpodder_long` in MariaDB), restore the copy of `config.php` the script left in `/var/backups/nextcloud/`, restart `notify_push`, maintenance mode off. The script's header spells it out. Writes since the switch are lost.
- After phase 4: restore from the last MariaDB dump.

## Open Questions

- Whether to keep the last MariaDB dump outside restic as well (for example next to the off-site copy of `add-offsite-backup-copy`). This decides only where one extra file goes, not the procedure.
