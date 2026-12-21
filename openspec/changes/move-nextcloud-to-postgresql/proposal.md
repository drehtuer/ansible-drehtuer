# Move Nextcloud to PostgreSQL and remove MariaDB

## Why

Once `add-postgresql` is done, MariaDB has two users left: Nextcloud and the mysqld exporter that watches it. Moving Nextcloud to PostgreSQL lets MariaDB go, along with:
- its root-account reconciliation;
- its dump path in the backup;
- the exporter;
- the `ansible.mariadb` collection.

`carcosa` then runs one database server instead of two. Nextcloud supports PostgreSQL fully. Nothing else on the host uses MariaDB: GoAccess has no database.

## What Changes

- **Conversion.** `occ db:convert-type --all-apps pgsql <user> 127.0.0.1 <database>` copies the schema and data into the PostgreSQL database and account created through `add-postgresql`, then switches `config.php`.
  - Run it once, by hand, in a maintenance window, with Nextcloud in maintenance mode and a fresh MariaDB dump taken first.
  - The password has to reach `occ` without appearing on a command line visible in `ps`.
- **Rehearsal first.** The conversion is rehearsed on `yuggoth` with a copy of production data restored from the backup, so it follows `rehearse-backup-restore`.
- **`roles/cloud` switches to PostgreSQL:**
  - `occ maintenance:install` uses `--database pgsql`;
  - "Own database and account" creates the PostgreSQL database and account;
  - the dump before each upgrade ("Database dump before every schema migration") uses `pg_dump` in place of `mariadb-dump`.
- **gpoddersync widening, carried over to PostgreSQL.** gpoddersync still creates `podcast`, `episode` and `guid` at `VARCHAR(500)` and silently drops any episode action that does not fit, so the widening to `VARCHAR(1000)` stays. On PostgreSQL it is simpler than on MariaDB:
  - Raising a `VARCHAR` length is a metadata-only `ALTER TABLE ... ALTER COLUMN ... TYPE varchar(1000)`, with no table rewrite. Unlike MySQL, the unique index does not refuse the change.
  - The one limit is that a btree index entry can be at most about 2.7 kB. The long URLs seen so far are 516–612 ASCII characters, far below that. To remove the limit entirely, the role replaces gpoddersync's unique index with a unique index on an md5 of the same columns. That gives the same whole-value uniqueness the MariaDB hash index gives today.
  - The role re-asserts the widening (and the index, if replaced) on every run, as it does now, so an app update that recreates the columns at 500 is corrected.
  - "gpoddersync widening requires MariaDB" is rewritten for PostgreSQL, not dropped. Rewriting gpoddersync itself is not needed for this move.
- **Conversion trap: gpoddersync's long rows.** `occ db:convert-type` builds the target schema from each app's own definitions, which means `VARCHAR(500)` for gpoddersync, and then copies the rows. The rows that exist only because of the widening (516–612 characters) will not fit. The rehearsal has to show how the conversion behaves on them, and the procedure has to keep them. One way: convert, widen in PostgreSQL, then copy that table's rows across separately.
- **MariaDB is removed once the converted instance is verified:**
  - `roles/database`: the MariaDB tasks, the bind drop-in and the root reconciliation go, and the packages are purged;
  - `roles/backup`: the MariaDB dump path goes;
  - `roles/monitoring`: the mysqld exporter, its `prometheus@localhost` account and the `mysql_up` alert go;
  - `requirements.yml`: `ansible.mariadb` goes.
- **`migrate-mysql-modules-to-ansible-mariadb` becomes unnecessary.** If this change lands first, that change is deleted, not archived. If MariaDB has to stay longer, that change is still worth doing on its own.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `cloud`: the database, account, installer and upgrade-dump requirements move from MariaDB to PostgreSQL. The gpoddersync widening is restated for PostgreSQL: a metadata-only widen, with the unique index optionally replaced by one on an md5 of its columns.
- `database`: the MariaDB requirements are removed. PostgreSQL and Redis remain.
- `backup`: "Every database is dumped" covers PostgreSQL only.
- `monitoring`: the MariaDB exporter requirement and `mysql_up` are removed.
- `host-build`: the database role precedes `backup` because of what PostgreSQL holds, not MariaDB.
- `sshd`: "Forwarding disabled" names PostgreSQL instead of MariaDB among the loopback-only services.
- `tooling-and-ci`: no collection held back by Renovate remains (the `community.mysql` rule is already gone if `migrate-mysql-modules-to-ansible-mariadb` landed first).

## Impact

- `roles/cloud`, `roles/database`, `roles/backup`, `roles/monitoring`, `requirements.yml`, the inventories (MariaDB keys and vaulted passwords removed), the molecule scenarios, and `doc/BACKUP.adoc` (restore order).
- **Needs a maintenance window on `carcosa`.** Nextcloud is unavailable for the length of the conversion, so measure that during the rehearsal.
- **Ordering:**
  1. `add-postgresql` and `rehearse-backup-restore` first.
  2. Convert on `yuggoth`, then on `carcosa`.
  3. Run the cloud playbook against the converted instance.
  4. Only then remove MariaDB, in a later playbook run.
- **Verified on `carcosa`:**
  - the admin overview shows no database warnings;
  - desktop and mobile clients sync;
  - the gpoddersync episode actions survive, including those with URLs over 500 characters;
  - a backup restores from the PostgreSQL dumps.
