# Design

## Context

After `add-postgresql`, `carcosa` runs PostgreSQL and MariaDB side by side. MariaDB's remaining users are Nextcloud (database `cloud.mysql.nextcloud.database`, account `cloud.mysql.nextcloud.user`) and the mysqld exporter.

`roles/cloud` talks to MariaDB through `community.mysql` in three places:
- creating the account;
- the pre-upgrade dump;
- the gpoddersync widening, which relies on MariaDB turning an oversized unique index into a hash index.

`roles/backup` dumps MariaDB with a root credential file. `requirements.yml` holds `community.mysql` at 4.3.0, and the open change `migrate-mysql-modules-to-ansible-mysql` exists only because of that pin.

The motivation is in `proposal.md`; the target behaviour is in the spec deltas.

## Goals / Non-Goals

**Goals:**
- Nextcloud on PostgreSQL with every row kept, including gpoddersync episode actions longer than 500 characters.
- MariaDB, its exporter, its dump path and `community.mysql` removed afterwards.
- A conversion rehearsed on `yuggoth` with real data before `carcosa` sees it.

**Non-Goals:**
- Rewriting gpoddersync. The widening and the index replacement keep its data intact without touching its code.
- Changing Nextcloud's Redis use, caching or file layout.
- Tuning PostgreSQL for Nextcloud beyond what the rehearsal shows is needed.

## Decisions

### Convert with `occ db:convert-type`, run by hand

Nextcloud's own converter creates the target schema from each app's migrations, copies the data in chunks and switches `config.php`. It understands Nextcloud's schema (prefixes, app tables, sequences) better than a generic `pgloader` run would.

It runs once, interactively, in a maintenance window, without `--password`, so it prompts for the password and the password never appears in `ps` or shell history. Ansible does not run it: it is a one-time migration, not convergent state.

The alternative, `pgloader` straight from MariaDB, would have to reproduce Nextcloud's PostgreSQL types and sequences by hand.

### Keep gpoddersync's long rows by moving them aside around the conversion

`db:convert-type` creates `gpodder_episode_action` from gpoddersync's own migration, at `VARCHAR(500)`. Copying a 516–612-character row into it fails with "value too long", which aborts the conversion. The procedure, inside the same maintenance window:

1. On MariaDB, copy the rows where any of `podcast`, `episode` or `guid` is longer than 500 characters to a side table, and export them as well (`SELECT ... INTO OUTFILE` or `mariadb --batch`).
2. Delete those rows from the source table.
3. Run `occ db:convert-type --all-apps pgsql <user> 127.0.0.1 <database>`.
4. In PostgreSQL, widen the three columns to `VARCHAR(1000)` and replace the unique index (see below).
5. Insert the set-aside rows, keeping their ids, then move the table's id sequence past the highest id (`setval`).
6. Compare row counts between the MariaDB table (before the deletion) and the PostgreSQL table.

Two alternatives were rejected:
- **Editing gpoddersync's migration to 1000 before the conversion.** It changes a signed app's code: an integrity warning until the next app update, and a change that has to be remembered.
- **Dropping the long rows.** That is the data loss the widening exists to prevent.

### Widen with a plain `ALTER`, and index an md5 of each widened column

On PostgreSQL, raising a `VARCHAR` length is a metadata-only `ALTER TABLE ... ALTER COLUMN ... TYPE varchar(1000)`. The role passes each column's current collation explicitly, because `ALTER COLUMN TYPE` would otherwise reset it to the default.

A btree index entry is limited to about 2.7 kB. Today's long values are around 600 bytes, so gpoddersync's own unique index would work in practice. The role still replaces each of gpoddersync's unique indexes over a widened column with a unique index on `md5(<column>)` for the widened columns, keeping the other columns as they are. That removes the limit entirely and keeps uniqueness over the whole value, as MariaDB's hash index does today.

The replacement:
- keeps the error class: a duplicate is still a unique violation (SQLSTATE 23505), which gpoddersync catches and turns into an update;
- is re-asserted on every run, like the widening, because an app update can recreate the original index.

The role reads the index definitions from `pg_indexes`, also in check mode, rather than hard-coding gpoddersync's index names.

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

### `migrate-mysql-modules-to-ansible-mysql` is deleted, not archived

Its goal (moving off the `community.mysql` 4.3.0 pin) disappears with MariaDB. If this change lands first, that change directory and the Renovate rule pointing at it are deleted. If MariaDB has to stay longer, that change remains worth doing on its own.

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
   1. Maintenance mode on.
   2. Take a fresh MariaDB dump.
   3. Set the long gpoddersync rows aside.
   4. Run `occ db:convert-type`, widen, re-insert, fix the sequence.
   5. Maintenance mode off.
   6. Run `playbooks/cloud.yml`.
   7. Check the admin overview and client sync.
5. **Phase 4 (later run).** After at least one nightly backup on PostgreSQL has restored on `yuggoth`, deploy the MariaDB removal: `playbooks/database.yml`, `playbooks/backup.yml`, `playbooks/monitoring.yml`, `playbooks/cloud.yml`. Then purge `mariadb-server`, `mariadb-client` and `prometheus-mysqld-exporter`, and remove `/var/lib/mysql` only after a final MariaDB dump has been taken and kept outside the host.

**Rollback:**
- Before phase 4: set `config.php` back to `dbtype: mysql` with the MariaDB credentials, accepting the loss of writes since the switch.
- After phase 4: restore from the last MariaDB dump.

## Open Questions

- Whether to keep the last MariaDB dump outside restic as well (for example next to the off-site copy of `add-offsite-backup-copy`). This decides only where one extra file goes, not the procedure.
