# Tasks

## 1. Prerequisites

- [ ] 1.1 Confirm `add-postgresql` is archived (verified on `carcosa`) and `rehearse-backup-restore` is done. Verify: `openspec list` shows neither as open, and `openspec/specs/database/spec.md` contains "PostgreSQL listens on loopback for both address families".

## 2. Phase 1: cloud role learns PostgreSQL, no switch yet

- [ ] 2.1 Add `cloud.postgresql.nextcloud` (`database`, `user`, vaulted `password`) to `roles/cloud/defaults/main.yml`, `roles/cloud/meta/argument_specs.yml`, `inventories/group_vars/{production,testlab}/cloud.yml` and `inventories/test/group_vars/all/cloud.yml`, keeping `cloud.mysql` for now. Verify: `invoke lint` passes.
- [ ] 2.2 Add `php-pgsql` to `cloud_packages` in `roles/cloud/tasks/main.yml`, next to `php-mysql`, with the PHP-FPM reload the list already notifies. Without `pdo_pgsql`, `occ db:convert-type`, `occ maintenance:install --database pgsql` and every request after the switch fail. Verify: on `yuggoth`, `php -m` lists `pdo_pgsql` for the CLI and the FPM pool's `phpinfo` does too.
- [ ] 2.3 In `roles/cloud/tasks/main.yml`, create the PostgreSQL database and owner account with `community.postgresql` as `become_user: postgres` (no superuser privileges, `CONNECT` revoked from `PUBLIC`). Verify: a run on `yuggoth` creates them, and a second run reports no change.
- [ ] 2.4 Read `config.php`'s `dbtype` (also in check mode), and guard the MariaDB tasks (`mysql_user`, `mysql_db` dump, gpoddersync widening) and their new PostgreSQL counterparts by it. Verify: `invoke check-drift` on `yuggoth` with MariaDB still active reports no change.
- [ ] 2.5 Add the PostgreSQL paths:
  - the pre-upgrade dump as a root `shell` task running `runuser -u postgres -- pg_dump --format=custom <database>` with its output redirected to `<dump_dir>/nextcloud-<installed>-to-<pinned>.dump`, the way `add-postgresql`'s backup run dumps. `community.postgresql.postgresql_db` `state: dump` does not fit: run as `postgres` it cannot write into the root-only `0700` directory, and run as root it cannot log in, since the socket rule is `peer`;
  - the gpoddersync widening through `postgresql_query`, passing each column's collation;
  - the md5 unique-index replacement, read from `pg_indexes`;
  - `occ maintenance:install --database pgsql` for fresh installs.

  Verify: `invoke test-static` renders, and the `-v` read tasks print the live column width and index definitions under check mode.
- [ ] 2.6 In `roles/cloud/templates/notify_push.service.j2`, add `postgresql.service` to the unit's `After=` and `Wants=`, next to `mariadb.service` for now. The unit change restarts the daemon once; it reads the database settings from `config.php` only at start. Add `notify_push` and the running release's PHP-FPM unit to `upgrade.services_stopped` in the production and testlab inventories, so neither writes while `roles/upgrade` moves the PostgreSQL cluster. Verify: `systemd-analyze verify` accepts the rendered unit in `invoke test-static`.
- [ ] 2.7 Deploy `playbooks/cloud.yml` to `yuggoth`, then `carcosa`. Verify: Nextcloud still runs on MariaDB, and the empty PostgreSQL database exists.

## 3. Phase 2: rehearsal on the lab

- [ ] 3.1 Restore production's Nextcloud data and MariaDB dump onto `yuggoth` from the backup (procedure from `rehearse-backup-restore`). Verify: `occ status` on `yuggoth` reports the production version, installed.
- [ ] 3.2 Run the design's conversion procedure:
  1. maintenance mode on;
  2. set aside gpoddersync rows over 500 characters into a side table and an export;
  3. delete them from the source;
  4. `occ db:convert-type --all-apps pgsql <user> 127.0.0.1 <database>`, answering the password prompt;
  5. widen and replace the index;
  6. re-insert the rows and `setval` the sequence;
  7. restart `notify_push`, which still holds its MariaDB connection from before the conversion;
  8. maintenance mode off.

  Record the duration. Verify: the gpoddersync row count matches the count before the deletion, and `occ status` shows `dbtype` `pgsql`.
- [ ] 3.3 Run `playbooks/cloud.yml` against the converted lab instance. Verify:
  - the admin overview shows no database warning;
  - `occ db:add-missing-indices` reports nothing missing that the role would fight over;
  - a 600-character episode action stores;
  - a duplicate is treated as an update;
  - a file changed on the server reaches a connected desktop client without waiting for its poll, so `notify_push` reads PostgreSQL.
- [ ] 3.4 Rehearse a Nextcloud upgrade on PostgreSQL on `yuggoth`, since the dump step otherwise first runs at the first real upgrade after the switch. If a release newer than the pin exists, pin it for `yuggoth` only and run `playbooks/cloud.yml`; otherwise run the dump step on its own. Verify: `nextcloud-<installed>-to-<pinned>.dump` appears in the dump directory, root-owned and not readable by others, `pg_restore --list` reads it, and with a newer release `occ status` reports it.
- [ ] 3.5 Write the measured window and any extra trap from the rehearsal into `design.md` (and into the `cloud` spec delta if it is a lasting behaviour). Verify: `openspec validate move-nextcloud-to-postgresql --strict` passes.

## 4. Phase 3: switch on production

- [ ] 4.1 In an announced maintenance window on `carcosa`, take a fresh MariaDB dump and run the same procedure as 3.2. Verify: same row-count and `dbtype` checks as 3.2.
- [ ] 4.2 Run `playbooks/cloud.yml` against `carcosa` (`--hosts=production`). Verify:
  - the admin overview is clean;
  - a desktop and a mobile client sync;
  - gpoddersync episode actions over 500 characters are present;
  - a file changed on the server reaches a connected desktop client at once (`notify_push` restarted by the procedure).
- [ ] 4.3 Let one nightly backup run, then restore its PostgreSQL dump of Nextcloud on `yuggoth` with `pg_restore`. Verify: the restored instance starts and lists the same files and calendars.

## 5. Phase 4: remove MariaDB

- [ ] 5.1 `roles/database`: remove the MariaDB tasks, handlers, `templates/mysql/` and `database.mysql` from defaults, argument spec and every inventory copy; purge `mariadb-server`, `mariadb-client` and `python3-mysqldb`. Verify: `invoke lint` passes and `invoke test-static` renders.
- [ ] 5.2 `roles/backup`:
  - remove the MariaDB dump path from `templates/backup-run.sh.j2`, `templates/mariadb.cnf.j2`, `backup.mysql` and the credential check;
  - remove the leftover defaults file from `/etc/restic`;
  - order the unit after `postgresql.service` only;
  - drop `/var/backups/mysql` from `backup.paths`.

  Verify: the rendered script passes `bash -n` in `invoke test-static`.
- [ ] 5.3 `roles/monitoring`: remove the mysqld exporter, its account task, its scrape job, `mysql_up` from the `services` rules and `monitoring.exporters.mysqld` from defaults and inventories; uninstall `prometheus-mysqld-exporter`. Verify: `promtool check config` and `promtool check rules` pass in the role's validation.
- [ ] 5.4 `roles/cloud`: remove the MariaDB branches, `cloud.mysql`, the `dbtype` guard, `mysql_db`-related tasks, `mariadb.service` from the `notify_push` unit, and `php-mysql` from `cloud_packages`. Removing a name from that list uninstalls nothing, so add an `apt` task with `state: absent` for `php-mysql` and the versioned `php<version>-mysql` it depends on, notifying the PHP-FPM reload. Verify: `invoke lint` passes, and after a run on `yuggoth` `php -m` no longer lists `pdo_mysql`, the push daemon is running, and Nextcloud still answers.
- [ ] 5.5 Remove `ansible.mariadb` (or `community.mysql` and its `allowedVersions` rule in `.github/renovate.json5`, if `migrate-mysql-modules-to-ansible-mariadb` has not landed) from `requirements.yml`; delete `openspec/changes/migrate-mysql-modules-to-ansible-mariadb/` if it is still open. Verify: `invoke lint` passes, which includes `openspec validate --all --strict`.
- [ ] 5.6 Update `doc/BACKUP.adoc` (restore order with `pg_restore`, no MariaDB) and any page naming MariaDB. Verify: `invoke docs` renders without warnings and `grep -ri mariadb doc/` finds only history notes.
- [ ] 5.7 Run `invoke lint` and `invoke test-static`. Verify: both pass.

## 6. Verification on the hosts

- [ ] 6.1 Deploy `playbooks/database.yml`, `playbooks/backup.yml`, `playbooks/monitoring.yml` and `playbooks/cloud.yml` to `yuggoth` (`--hosts=yuggoth`). Verify:
  - nothing listens on 3306;
  - a backup run dumps only PostgreSQL;
  - `pg_up` is 1 and there is no `mysqld` job;
  - Nextcloud is healthy.
- [ ] 6.2 Take a final MariaDB dump on `carcosa` and keep it outside the host, then deploy the same playbooks to `carcosa` (`--hosts=production`). Verify: the same checks as 6.1, and `invoke check-drift` reports no change afterwards.

## Workflow follow-up

- Archive the change once 6.2 is verified on `carcosa`.
- When archiving, update the Purpose of `openspec/specs/database/spec.md` and `openspec/specs/cloud/spec.md`, which still name MariaDB.
- If `self-host-renovate` was archived first, re-copy "Renovate watches every pin" from the then-current `tooling-and-ci` spec before archiving.
- `backup` "Snapshot scope" is also modified by `add-postgresql` and `add-forgejo`, both archived before this change. Before archiving, copy it again from the then-current `backup` spec and re-apply only this change's edit (dropping the MariaDB dump directory), so Forgejo's data directory and its scenario stay.
