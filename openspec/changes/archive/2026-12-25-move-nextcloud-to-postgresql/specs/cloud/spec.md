## ADDED Requirements

### Requirement: gpoddersync uniqueness covers the whole value
The role SHALL replace each unique index gpoddersync defines on `<dbtableprefix>gpodder_episode_action` over a widened column with a unique index of the same name that keeps the other columns and indexes an md5 of each widened column, re-asserted on every run. No value length can then exceed PostgreSQL's btree entry limit (about 2.7 kB), and uniqueness stays on the whole value. The statements SHALL use Nextcloud's own account.

#### Scenario: Very long episode URL
- **WHEN** a client stores an episode action whose `episode` value is 1000 characters long and, made of three-byte UTF-8 characters, 3000 bytes
- **THEN** the action is stored, and storing the same action again is rejected as a unique violation, which gpoddersync treats as an update

#### Scenario: App update recreates the original index
- **GIVEN** an app update recreated gpoddersync's own unique index
- **WHEN** the role runs
- **THEN** the original index is replaced again, under its own name, and exactly one unique index covers those columns

## MODIFIED Requirements

### Requirement: Own database and account
The role SHALL create the PostgreSQL database `cloud.postgresql.nextcloud.database`, owned by the account `cloud.postgresql.nextcloud.user`, which authenticates with its vaulted password over loopback, holds no `SUPERUSER`, `CREATEDB`, `CREATEROLE` or `REPLICATION`, and can connect to no other database.

#### Scenario: Database provisioned
- **WHEN** the role runs
- **THEN** the Nextcloud account can use its own database and has no grants on any other

### Requirement: Installer runs unattended on an uninstalled host
When `config/config.php` does not exist, the role SHALL run `occ maintenance:install` against PostgreSQL (`--database pgsql`, host `127.0.0.1`) with the database credentials, the admin account `cloud.nextcloud.admin` and `cloud.nextcloud.data_dir`, without logging its arguments. When `config.php` exists the installer SHALL NOT run and the admin credentials SHALL have no effect.

#### Scenario: Unpacked but not installed
- **GIVEN** the release is extracted and `config/config.php` is absent
- **WHEN** the role runs with a non-empty admin password
- **THEN** Nextcloud is installed and `occ status` reports `installed: true`

#### Scenario: Already installed
- **GIVEN** `config/config.php` exists
- **WHEN** the role runs
- **THEN** the installer is skipped

### Requirement: Database dump before every schema migration
Each upgrade SHALL dump the Nextcloud database, after maintenance mode is on, with `pg_dump --format=custom` run as the system user `postgres` over the socket, to `cloud.nextcloud.upgrade.dump_dir` (root-owned, mode 0700) as `nextcloud-<installed>-to-<pinned>.dump`. Root SHALL open the dump file and receive `pg_dump`'s output, since `postgres` cannot write into that directory. `pg_dump` reads one consistent snapshot, and `peer` needs no password.

#### Scenario: Upgrade from 34.0.3 to 34.0.4
- **WHEN** the upgrade runs
- **THEN** `/var/backups/nextcloud/nextcloud-34.0.3-to-34.0.4.dump` exists before `occ upgrade` starts

### Requirement: gpoddersync episode actions are not silently lost
When gpoddersync is installed and its `<dbtableprefix>gpodder_episode_action` table exists, the role SHALL widen `podcast`, `episode` and `guid` to `VARCHAR(1000)`, keeping each column's collation and nullability, on every run where `episode` is narrower, so long signed enclosure URLs are stored rather than discarded with a 200 answer. On PostgreSQL, raising a `VARCHAR` length rewrites no table and no index refuses it.

#### Scenario: App update recreates narrow columns
- **GIVEN** an app update reset the columns to `VARCHAR(500)`
- **WHEN** the role runs
- **THEN** the columns are widened again and a 600-character episode URL is stored

#### Scenario: Converged host
- **GIVEN** `episode` is already 1000 wide
- **WHEN** the role runs
- **THEN** no statement is executed

### Requirement: Drift checks read the live state
Every read the role's decisions depend on (PHP version, `occ status`, app list, Mail setting, gpoddersync column width and indexes, integrity results, updater backups) SHALL run under check mode, so `invoke check-drift` evaluates real conditions. A `command` or `postgresql_query` write reports *skipped* in check mode whether guarded out or deferred, so the read's `-v` output is the authoritative answer.

#### Scenario: Drift in a command-managed setting
- **WHEN** a check-mode run with `-v` happens while the Mail default is wrong
- **THEN** the read task prints the live value, even though the write is shown as skipped

## REMOVED Requirements

### Requirement: gpoddersync widening requires MariaDB
**Reason**: Nextcloud no longer runs on MariaDB, and MariaDB is removed from the host. The hash-index conversion it relied on does not exist on PostgreSQL.
**Migration**: The widening is a plain `ALTER COLUMN ... TYPE varchar(1000)` on PostgreSQL ("gpoddersync episode actions are not silently lost"), and whole-value uniqueness comes from the md5 index ("gpoddersync uniqueness covers the whole value").
