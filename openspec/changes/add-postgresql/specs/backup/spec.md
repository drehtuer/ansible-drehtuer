## ADDED Requirements

### Requirement: Every PostgreSQL database is dumped
With `backup.postgresql.enabled` the run SHALL dump every database `pg_database` lists except the templates, each with `pg_dump --format=custom` run as the system user `postgres` over the socket, plus roles and grants with `pg_dumpall --globals-only`. Each dump SHALL be written to a temporary name and renamed into `backup.postgresql.dump_dir` (`0700`).

#### Scenario: Database added later
- **GIVEN** a consuming role created a new database
- **WHEN** the next backup runs
- **THEN** that database is dumped without any configuration change

#### Scenario: Interrupted dump
- **WHEN** a dump is interrupted
- **THEN** only the temporary file is incomplete and the previous dump of that database is still in place

### Requirement: No stored PostgreSQL credential
The PostgreSQL dumps SHALL authenticate by `peer` as the system user `postgres`, so the backup stores no PostgreSQL password and `backup.postgresql` has no credential to refuse to run without.

#### Scenario: Drift check
- **WHEN** `invoke check-drift` runs the backup playbook with `--diff`
- **THEN** no PostgreSQL credential is written or shown

### Requirement: Empty PostgreSQL database list refused
If `pg_database` lists no database to dump, the run SHALL fail instead of snapshotting, so an unreachable server, a missing client or a changed socket cannot snapshot the previous night's dumps and report success.

#### Scenario: PostgreSQL unreachable
- **WHEN** the database listing returns nothing
- **THEN** the run exits with an error and no snapshot or pruning happens

## MODIFIED Requirements

### Requirement: Snapshot scope
Each run SHALL snapshot every existing path in `backup.paths`: the MariaDB and PostgreSQL dump directories, `/home`, `/var/lib/rspamd/dkim`, `/etc/letsencrypt`, Nextcloud's `config` and `data` directories, and on production the Valheim world `/srv/valheim/config/worlds_local`, but not the Valheim server's own zip backups. A listed path that does not exist SHALL be skipped and logged; if none exists the run SHALL fail.

#### Scenario: Host without RSpamd
- **GIVEN** `/var/lib/rspamd/dkim` does not exist on the host
- **WHEN** the backup runs
- **THEN** the path is skipped with a log line and the other paths are snapshotted

#### Scenario: Nothing to back up
- **WHEN** none of the listed paths exists
- **THEN** the run fails without taking a snapshot

### Requirement: Dumps before the snapshot
Database dumps SHALL complete before the restic snapshot is taken, and the snapshot SHALL read the dump files, never a live `/var/lib/mysql` or `/var/lib/postgresql`.

#### Scenario: Snapshot contents
- **WHEN** a snapshot is restored
- **THEN** it contains that night's dump files from the dump directories

### Requirement: Service units
`backup.service` and `backup-check.service` SHALL be root oneshots with `Nice=10` and idle I/O scheduling, ordered after `network-online.target` (and `mariadb.service` and `postgresql.service` for the backup), with `CacheDirectory=restic` and `RESTIC_CACHE_DIR=/var/cache/restic`, since a unit has no `HOME` and restic would otherwise run without a cache.

#### Scenario: Run through systemd
- **WHEN** the backup runs from its unit
- **THEN** restic uses `/var/cache/restic` and logs no cache warning
