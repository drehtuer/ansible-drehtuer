# Tasks

## 1. Prerequisites

- [ ] 1.1 Confirm `add-postgresql` is archived (verified on `carcosa`) and `rehearse-backup-restore` is done. Verify: `openspec list` shows neither as open, and `openspec/specs/database/spec.md` contains "PostgreSQL listens on loopback for both address families".

  Note (2026-12-22): `add-postgresql` is verified on `carcosa` and is being archived separately; `rehearse-backup-restore` is still open, with none of its tasks done. This change went ahead without it: the restore for 3.1 was done by hand from carcosa's restic repository (see 3.1), and 4.3 restored Nextcloud's database from a nightly PostgreSQL dump.

## 2. Phase 1: cloud role learns PostgreSQL, no switch yet

- [x] 2.1 Add `cloud.postgresql.nextcloud` (`database`, `user`, vaulted `password`) to `roles/cloud/defaults/main.yml`, `roles/cloud/meta/argument_specs.yml`, `inventories/group_vars/{production,testlab}/cloud.yml` and `inventories/test/group_vars/all/cloud.yml`, keeping `cloud.mysql` for now. Verify: `invoke lint` passes.

  Done: `cloud.postgresql.nextcloud` (`database`, `user`, `password`) plus `host` and `socket_dir`; new vaulted passwords for production and testlab. `invoke lint` passes.

- [x] 2.2 Add `php-pgsql` to `cloud_packages` in `roles/cloud/tasks/main.yml`, next to `php-mysql`, with the PHP-FPM reload the list already notifies. Without `pdo_pgsql`, `occ db:convert-type`, `occ maintenance:install --database pgsql` and every request after the switch fail. Verify: on `yuggoth`, `php -m` lists `pdo_pgsql` for the CLI and the FPM pool's `phpinfo` does too.

  Done: `php -m` lists `pdo_pgsql` on `yuggoth`; FPM serves Nextcloud on PostgreSQL (`status.php`), which needs it.

- [x] 2.3 In `roles/cloud/tasks/main.yml`, create the PostgreSQL database and owner account with `community.postgresql` as `become_user: postgres` (no superuser privileges, `CONNECT` revoked from `PUBLIC`). Verify: a run on `yuggoth` creates them, and a second run reports no change.

  Done: `postgresql_user`, `postgresql_db` (owner, UTF8) and `postgresql_privs` revoking `CONNECT` from `PUBLIC`, as `postgres` over the socket. Created on `yuggoth`; the next run reported no change. Note `postgresql_privs` needs `login_db` and `objs` in community.postgresql 5.x (`database` is gone).

- [x] 2.4 Read `config.php`'s `dbtype` (also in check mode), and guard the MariaDB tasks (`mysql_user`, `mysql_db` dump, gpoddersync widening) and their new PostgreSQL counterparts by it. Verify: `invoke check-drift` on `yuggoth` with MariaDB still active reports no change.

  Done: `occ config:system:get dbtype` (check mode too); a host without `config.php` counts as `pgsql`. The MariaDB database/account tasks, dump and widening run on `mysql` only, the PostgreSQL ones on `pgsql`; the PostgreSQL database and account are created either way. `invoke check-drift --hosts=yuggoth --playbook=playbooks/cloud.yml` on the restored, still-MariaDB instance: `changed=0`.

- [x] 2.5 Add the PostgreSQL paths:
  - the pre-upgrade dump as a root `shell` task running `runuser -u postgres -- pg_dump --format=custom <database>` with its output redirected to `<dump_dir>/nextcloud-<installed>-to-<pinned>.dump`, the way `add-postgresql`'s backup run dumps. `community.postgresql.postgresql_db` `state: dump` does not fit: run as `postgres` it cannot write into the root-only `0700` directory, and run as root it cannot log in, since the socket rule is `peer`;
  - the gpoddersync widening through `postgresql_query`, passing each column's collation;
  - the md5 unique-index replacement, read from `pg_indexes`;
  - `occ maintenance:install --database pgsql` for fresh installs.

  Verify: `invoke test-static` renders, and the `-v` read tasks print the live column width and index definitions under check mode.

  Done. The dump writes `<name>.tmp` under `umask 077` and renames it. The index replacement keeps the original index name (built under a temporary name, swapped in one transaction). A fresh `maintenance:install --database pgsql` on `yuggoth` worked as a non-superuser owner account, and the role widened and re-indexed gpoddersync's table on that install. Trap: Ansible's Jinja here does not unescape `\\1` inside a string literal, so the regex backreference is written `\1`.

- [x] 2.6 In `roles/cloud/templates/notify_push.service.j2`, add `postgresql.service` to the unit's `After=` and `Wants=`, next to `mariadb.service` for now. The unit change restarts the daemon once; it reads the database settings from `config.php` only at start. Add `notify_push` and the running release's PHP-FPM unit to `upgrade.services_stopped` in the production and testlab inventories, so neither writes while `roles/upgrade` moves the PostgreSQL cluster. Verify: `systemd-analyze verify` accepts the rendered unit in `invoke test-static`.

  Done: `postgresql.service` in `After=`/`Wants=`; `notify_push` and `php8.5-fpm` added to `upgrade.services_stopped` in `host_vars/carcosa` and `host_vars/hastur` (where the upgrade inventory lives). `invoke test-static` renders the unit but runs no `systemd-analyze verify`; checked on `yuggoth` by hand instead (`systemd-analyze verify` exit 0).

- [x] 2.7 Deploy `playbooks/cloud.yml` to `yuggoth`, then `carcosa`. Verify: Nextcloud still runs on MariaDB, and the empty PostgreSQL database exists.
  - carcosa, 2026-12-22 12:29, from `main` 9730734: `failed=0`, `changed=8`: the packages (`php-pgsql`), the account, the database and its `PUBLIC` revoke, the `notify_push` unit and its restart, and the deploy stamp. Afterwards `dbtype` is still `mysql`, `pdo_pgsql` is loaded, the `nextcloud` database exists, owned by `nextcloud`, and `status.php` answers 200.
  - `yuggoth` (2026-12-22): on the restored production instance, still on MariaDB, the run created the empty PostgreSQL database and account and left Nextcloud on `mysql`; the fresh-install path was also run (installs on PostgreSQL).

## 3. Phase 2: rehearsal on the lab

- [x] 3.1 Restore production's Nextcloud data and MariaDB dump onto `yuggoth` from the backup (procedure from `rehearse-backup-restore`). Verify: `occ status` on `yuggoth` reports the production version, installed.

  Done 2026-12-22 from snapshot `fae175c6` (02:37). Nextcloud data is 327 GiB, so only a subset went to `yuggoth` (605 MB): the whole database (`/var/backups/mysql/nextcloud.sql.gz`), `config/`, `appdata_*`, the encryption keys, `files_versions`, and the full files of the two small accounts; the files and trash bins of the two large accounts were left out. The code (`/var/www/nextcloud` without `data/` and `config/`, which the backup does not hold) was streamed read-only from `carcosa` with `tar`, so the app versions match. Everything was streamed over ssh, with no copy outside `yuggoth`. `config.php` was pointed at the lab's MariaDB account and `https://cloud.lab.lan`; the production host names resolve to 127.0.0.1 on `yuggoth`, so the Mail app's IMAP account cannot reach production. `occ status`: 35.0.4, installed.

- [x] 3.2 Run the design's conversion procedure:
  1. maintenance mode on;
  2. set aside gpoddersync rows over 500 characters into a side table and an export;
  3. delete them from the source;
  4. `occ db:convert-type --all-apps pgsql <user> 127.0.0.1 <database>`, answering the password prompt;
  5. widen and replace the index;
  6. re-insert the rows and `setval` the sequence;
  7. restart `notify_push`, which still holds its MariaDB connection from before the conversion;
  8. maintenance mode off.

  Record the duration. Verify: the gpoddersync row count matches the count before the deletion, and `occ status` shows `dbtype` `pgsql`.

  Done with `convert-to-postgresql.sh` (beside this file), after five failures that each became a fix in it; see design.md "Conversion traps found in the rehearsal". Two clean runs from a VM snapshot: Nextcloud in maintenance mode 111.5 s and 103.3 s, `db:convert-type` itself 107 s and 100 s. gpoddersync 3668 rows before and after (438 set aside and re-inserted), every other table's row count equal, `dbtype` `pgsql`.

- [x] 3.3 Run `playbooks/cloud.yml` against the converted lab instance. Verify:
  - the admin overview shows no database warning;
  - `occ db:add-missing-indices` reports nothing missing that the role would fight over;
  - a 600-character episode action stores;
  - a duplicate is treated as an update;
  - a file changed on the server reaches a connected desktop client without waiting for its poll, so `notify_push` reads PostgreSQL.

  Done, except the desktop client: no client can reach the lab. Instead a websocket client logged in to `/push/ws` as a test user and received `notify_file` 0.84 s after a WebDAV upload, and `occ notify_push:setup` passed every self-test step. Admin overview: no database warning once `db:add-missing-indices` has run (now step 8 of the script). 600-character and 1000×3-byte episode actions stored; duplicates updated. Lab-only: a systemd drop-in `ALLOW_SELF_SIGNED=true` for `notify_push`, because rustls refuses the seeded self-signed certificate.

- [x] 3.4 Rehearse a Nextcloud upgrade on PostgreSQL on `yuggoth`, since the dump step otherwise first runs at the first real upgrade after the switch. If a release newer than the pin exists, pin it for `yuggoth` only and run `playbooks/cloud.yml`; otherwise run the dump step on its own. Verify: `nextcloud-<installed>-to-<pinned>.dump` appears in the dump directory, root-owned and not readable by others, `pg_restore --list` reads it, and with a newer release `occ status` reports it.

  No release newer than 35.0.4 exists (35.0.5 is 404), so the dump step ran on its own, verbatim from the role: `nextcloud-35.0.4-to-35.0.4.dump`, root `0600` in the `0700` directory, `pg_restore --list` reads 214 tables of data, 3 s.

- [x] 3.5 Write the measured window and any extra trap from the rehearsal into `design.md` (and into the `cloud` spec delta if it is a lasting behaviour). Verify: `openspec validate move-nextcloud-to-postgresql --strict` passes.


  Done: design.md ("Conversion traps", "Rehearsal results", Migration Plan, rollback) and the `cloud` delta (index keeps its name). `openspec validate move-nextcloud-to-postgresql --strict` passes.
## 4. Phase 3: switch on production

- [x] 4.1 In an announced maintenance window on `carcosa`, take a fresh MariaDB dump and run the same procedure as 3.2. Verify: same row-count and `dbtype` checks as 3.2.
  - Ran `convert-to-postgresql.sh` from `main` on 2026-12-22.
  - Maintenance mode was on from 12:30:32 to 12:34:52, **260 s**, against 105 s on `yuggoth`. The converter accounts for almost all of it.
  - The MariaDB dump is `/var/backups/nextcloud/nextcloud-mariadb-20261222T123029.sql.gz` (21 MB), and the copy of the MariaDB-era config is `config.php.mariadb-20261222T123029`.
  - Afterwards: `dbtype` is `pgsql`. gpoddersync has 3669 rows in PostgreSQL, which is MariaDB's 3231 plus the 438 set aside in `nc_pgsql_gpodder_long`; the longest episode URL is 697 characters.
  - `PgSqlTools.php` is back to its original (sha256 `d3c86fbd…`, and a fresh `integrity:check-core` is clean). The script ran through to `db:add-missing-indices`.
  - The script's own timing output was lost: the Ansible run that started it hung after the script finished and was stopped. The times above come from the journal.
  - **The run exposed the password.** It went through a one-off playbook passing `NC_PG_PASSWORD` via `environment:`, which Ansible puts on the `sudo` command line, and sudo logs that line to the journal. The password was rotated straight afterwards (#289); see design.md.
- [x] 4.2 Run `playbooks/cloud.yml` against `carcosa` (`--hosts=production`). Verify:
  - Done 2026-12-22. The run reported `changed` only on "Index an md5 of each widened column instead" (both indexes) and the stamp, and `check-drift` afterwards shows only the stamp.
  - `occ setupchecks` has no database warning. Its "Errors in the log" are older, apart from the avatar `imagepng()` error, which has been logged since 2026-08.
  - The gpoddersync columns are `varchar(1000)` and the rows over 500 characters are present. `notify_push:self-test` passes, including "push server can load mount info from database".
  - The user confirmed that desktop and mobile clients sync after the switch. Push reaches clients through `notify_push`, whose self-test reads mount info from PostgreSQL.
  - the admin overview is clean;
  - a desktop and a mobile client sync;
  - gpoddersync episode actions over 500 characters are present;
  - a file changed on the server reaches a connected desktop client at once (`notify_push` restarted by the procedure).

- [x] 4.3 Let one nightly backup run, then restore its PostgreSQL dump of Nextcloud on `yuggoth` with `pg_restore`. Verify: the restored instance starts and lists the same files and calendars.
  - Verified 2026-12-24 with `nextcloud.dump` out of the scheduled restic snapshot `3c431ea2` (02:38), streamed from `carcosa` to `yuggoth` over ssh; its sha256 matches the dump on `carcosa`.
  - **Target.** The rehearsal instance of 3.1, whose `config.php` and data subset come from production. Its database was dropped first, then restored with the command of `doc/BACKUP.adoc` (`pg_restore --create --dbname=postgres`, plus `--exit-on-error`): 11 s, no error.
  - **Complete.** All 214 tables hold as many rows as the dump (692 314 in total).
  - **Same as `carcosa`.** Hashes of the records older than the dump are identical in both directions: 35 125 user files (id, path, size, mtime), 15 calendars, 4031 calendar objects with their content, 156 contacts, 3669 gpoddersync actions. `occ dav:list-calendars` prints the same for all four accounts.
  - **Running.** Nextcloud 35.0.4 starts on it. For all four accounts, the top-level file listing over WebDAV and the calendar objects over CalDAV match the database, and a file downloads in full from each of the two accounts whose files are on the lab. `db:add-missing-indices` finds nothing missing.
  - **On a host with another name**, `occ notify_push:setup https://cloud.<domain>/push` has to run after the restore, because the push server's URL is in the database. All its self-tests pass afterwards.
  - **Not covered:** `globals.sql` was not restored, since the lab's `nextcloud` role exists with its own password; and the contents of the two large accounts' files, which are not on the lab.
  - `yuggoth` was put back to its disk snapshot from before the test.

## 5. Phase 4: remove MariaDB

- [x] 5.1 `roles/database`: remove the MariaDB tasks, handlers, `templates/mysql/` and `database.mysql` from defaults, argument spec and every inventory copy; purge `mariadb-server`, `mariadb-client` and `python3-mysqldb`. Verify: `invoke lint` passes and `invoke test-static` renders.
- [x] 5.2 `roles/backup`:
  - remove the MariaDB dump path from `templates/backup-run.sh.j2`, `templates/mariadb.cnf.j2`, `backup.mysql` and the credential check;
  - remove the leftover defaults file from `/etc/restic`;
  - order the unit after `postgresql.service` only;
  - drop `/var/backups/mysql` from `backup.paths`.

  Verify: the rendered script passes `bash -n` in `invoke test-static`.

- [x] 5.3 `roles/monitoring`: remove the mysqld exporter, its account task, its scrape job, `mysql_up` from the `services` rules and `monitoring.exporters.mysqld` from defaults and inventories; uninstall `prometheus-mysqld-exporter`. Verify: `promtool check config` and `promtool check rules` pass in the role's validation.
- [x] 5.4 `roles/cloud`: remove the MariaDB branches, `cloud.mysql`, the `dbtype` guard, `mysql_db`-related tasks, `mariadb.service` from the `notify_push` unit, and `php-mysql` from `cloud_packages`. Removing a name from that list uninstalls nothing, so add an `apt` task with `state: absent` for `php-mysql` and the versioned `php<version>-mysql` it depends on, notifying the PHP-FPM reload. Verify: `invoke lint` passes, and after a run on `yuggoth` `php -m` no longer lists `pdo_mysql`, the push daemon is running, and Nextcloud still answers.
- [x] 5.5 Remove `ansible.mariadb` (or `community.mysql` and its `allowedVersions` rule in `.github/renovate.json5`, if `migrate-mysql-modules-to-ansible-mariadb` has not landed) from `requirements.yml`; delete `openspec/changes/migrate-mysql-modules-to-ansible-mariadb/` if it is still open. Verify: `invoke lint` passes, which includes `openspec validate --all --strict`.
- [x] 5.6 Update `doc/BACKUP.adoc` (restore order with `pg_restore`, no MariaDB) and any page naming MariaDB. Verify: `invoke docs` renders without warnings and `grep -ri mariadb doc/` finds only history notes.
- [x] 5.7 Run `invoke lint` and `invoke test-static`. Verify: both pass.

## 6. Verification on the hosts

- [x] 6.1 Deploy `playbooks/database.yml`, `playbooks/backup.yml`, `playbooks/monitoring.yml` and `playbooks/cloud.yml` to `yuggoth` (`--hosts=yuggoth`). Verify:
  - nothing listens on 3306;
  - a backup run dumps only PostgreSQL;
  - `pg_up` is 1 and there is no `mysqld` job;
  - Nextcloud is healthy.

  Verified 2026-12-25 on the rehearsal instance:
  - **MariaDB:** nothing listens on 3306, the server and client packages are gone, and `/var/lib/mariadb` (512 MB) is still there. The purge deletes the data directory if the package's debconf question is answered with yes, so the role answers it with no first.
  - **Backup:** a run through `backup.service` dumped `forgejo`, `nextcloud`, `postgres` and the globals, held Nextcloud in maintenance mode only while dumping, and took the snapshot without `/var/backups/mysql`. Maintenance mode used to sit in the MariaDB block; it now surrounds the PostgreSQL dump.
  - **Monitoring:** `pg_up` is 1, there is no `mysql` job and no `MysqlDown` rule. The `mysql` job was called that, not `mysqld`.
  - **Nextcloud:** 35.0.4 answers, `php -m` lists `pdo_pgsql` and no MySQL driver, and the push self-test passes. Its mount check is skipped on this instance because `oc_mounts` is empty, as it was in the backup of 2026-12-23.
  - **Found on the way:** a changed `notify_push` unit restarted the daemon right before its self-test, which then failed with a 502. The role now waits for the port; a forced restart passed.
  - `invoke check-drift` of the four playbooks reports only the deploy stamp.

- [x] 6.2 Take a final MariaDB dump on `carcosa` and keep it outside the host, then deploy the same playbooks to `carcosa` (`--hosts=production`). Verify: the same checks as 6.1, and `invoke check-drift` reports no change afterwards.
  - The data directory there is `/var/lib/mysql`, because the host was upgraded from an older release. Check that it is still there after the `database` run.
  - The `database` run restarts PostgreSQL once, for a changed comment in its drop-in. `playbooks/sshd.yml` has a changed comment too.
  - `/var/backups/mysql` leaves the snapshot. Delete it and `/var/lib/mysql` by hand once the final dump is safe outside the host.

  Verified 2026-12-25 on `carcosa`:
  - **Final dump:** `mariadb-dump --all-databases`, 270 tables including `nc_pgsql_gpodder_long`, 22 MB compressed. It is kept outside the host, and its sha256 matches the original's.
  - **MariaDB:** nothing listens on 3306, the server and client packages are gone, and `/var/lib/mysql` (741 MB) is still there.
  - **Backup:** a run through `backup.service` dumped `forgejo`, `nextcloud`, `postgres` and the globals, left `/var/backups/mysql` alone and took the snapshot in 37 s. Maintenance mode was off afterwards.
  - **Monitoring:** `pg_up` is 1, there is no `mysql` job and no `MysqlDown` rule, every target is up, and only `Watchdog` fires.
  - **Nextcloud:** 35.0.4 answers on both domains, `php -m` lists `pdo_pgsql` and no MySQL driver, and `notify_push:self-test` passes, the mount check included.
  - `invoke check-drift` of the four playbooks reports no change.
  - **Not done:** `/var/lib/mysql`, `/var/backups/mysql` and the dump's original in `/root` are still on the host, to be deleted by hand.

## Workflow follow-up

- Archive the change once 6.2 is verified on `carcosa`.
- When archiving, update the Purpose of `openspec/specs/database/spec.md` and `openspec/specs/cloud/spec.md`, which still name MariaDB.
- If `self-host-renovate` was archived first, re-copy "Renovate watches every pin" from the then-current `tooling-and-ci` spec before archiving.
- `backup` "Snapshot scope" is also modified by `add-postgresql` and `add-forgejo`, both archived before this change. Before archiving, copy it again from the then-current `backup` spec and re-apply only this change's edit (dropping the MariaDB dump directory), so Forgejo's data directory and its scenario stay.
