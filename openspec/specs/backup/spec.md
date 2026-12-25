# backup Specification

## Purpose

Take nightly restic snapshots of the state a playbook run cannot reproduce — database dumps, home directories and Maildirs, the secrets generated on the host, Nextcloud's configuration and data, Forgejo's data — verify the repository on a schedule, and report the outcome as metrics. The decisions behind the scope and the restore order are recorded in `doc/BACKUP.adoc`.

## Requirements

### Requirement: Refuse to run without credentials
Before installing or initialising anything, the role SHALL fail unless `backup.password` is non-empty and, while `backup.mysql.enabled` is true, `backup.mysql.login_password` is non-empty. A repository created with an empty password cannot be repaired afterwards.

#### Scenario: Missing repository password
- **GIVEN** `backup.password` is empty
- **WHEN** the backup role runs
- **THEN** it fails before restic is installed or a repository is created

### Requirement: Credentials on disk
The role SHALL write the repository password to `backup.password_file` and the MariaDB client credential to `backup.mysql.defaults_file`, both `root:root 0600` inside the `0700` directory `/etc/restic`, with `no_log`, and the scripts SHALL pass them by file (`RESTIC_PASSWORD_FILE`, `--defaults-extra-file`) and never on a command line.

#### Scenario: Drift check
- **WHEN** `invoke check-drift` runs the backup playbook with `--diff`
- **THEN** neither credential appears in the output or in `log/ansible.log`

### Requirement: Repository password held outside host and repository
The restic password SHALL be vault-encrypted in the inventory and SHALL additionally be kept somewhere neither the host nor this repository can lose, because it is not recoverable from the repository it opens.

#### Scenario: Host and workstation lost
- **WHEN** both the host and the workstation holding the vault password are lost
- **THEN** the repository password is still available from the independent copy

### Requirement: Repository initialised once
The role SHALL create a local repository's parent directory `root:root 0700`, probe the repository with `restic cat config` (also in check mode) and run `restic init` only when the probe fails.

#### Scenario: Existing repository
- **GIVEN** the repository at `backup.repository` is initialised
- **WHEN** the role runs
- **THEN** `restic init` is not run and the role reports no change

### Requirement: Local repository scope
The repository SHALL be local to the host (`/var/backups/restic`), covering a bad upgrade and a mistaken deletion; the role SHALL NOT copy anything off the host. Nextcloud's data directory has no off-site copy other than the sync clients, by decision. `backup.repository` accepts any restic repository string, so moving it off-host is an inventory change.

#### Scenario: Hardware loss
- **WHEN** the host's disk is lost
- **THEN** the local repository is lost with it, and recovery relies on whatever exists outside the host

### Requirement: Snapshot scope
Each run SHALL snapshot every existing path in `backup.paths`: the MariaDB and PostgreSQL dump directories, `/home`, `/var/lib/rspamd/dkim`, `/etc/letsencrypt`, Nextcloud's `config` and `data` directories, Forgejo's data directory `/var/lib/forgejo` where Forgejo runs, and on production the Valheim world `/srv/valheim/config/worlds_local`, but not the Valheim server's own zip backups. A listed path that does not exist SHALL be skipped and logged; if none exists the run SHALL fail.

#### Scenario: Host without RSpamd
- **GIVEN** `/var/lib/rspamd/dkim` does not exist on the host
- **WHEN** the backup runs
- **THEN** the path is skipped with a log line and the other paths are snapshotted

#### Scenario: Nothing to back up
- **WHEN** none of the listed paths exists
- **THEN** the run fails without taking a snapshot

#### Scenario: Forgejo repositories
- **GIVEN** Forgejo runs on the host
- **WHEN** the backup runs
- **THEN** the snapshot contains the repositories, LFS objects and attachments under `/var/lib/forgejo`, and its database is in the dump directory from the same run

### Requirement: Excludes
The snapshot SHALL exclude the patterns in `backup.excludes` via `backup.exclude_file`: Dovecot's rebuildable `dovecot.index*` and `dovecot.list.index*`, Nextcloud previews, per-user cache and uploads, Nextcloud's own log, and Forgejo's rebuildable search indexers, its queues and its sessions. `dovecot-uidlist` and `dovecot-keywords` SHALL NOT be excluded, since losing them makes clients re-download every message and loses message keywords.

#### Scenario: Restored Maildir
- **WHEN** a Maildir is restored from a snapshot
- **THEN** its `dovecot-uidlist` and `dovecot-keywords` are present and its index files are not

#### Scenario: Restored Forgejo data
- **WHEN** `/var/lib/forgejo` is restored from a snapshot
- **THEN** repositories, LFS objects and attachments are present and the indexers are rebuilt by Forgejo on start

### Requirement: Every database is dumped
With `backup.mysql.enabled` the run SHALL dump every database the server lists except `backup.mysql.skip_databases` (`information_schema`, `performance_schema`, `sys`) — the `mysql` database included, since it holds the grants — each with `mariadb-dump --single-transaction --routines --events --databases`, gzipped to a temporary name and renamed into `backup.mysql.dump_dir` (`0700`), so an interrupted dump never leaves a truncated file.

#### Scenario: Database added later
- **GIVEN** a new database is created on the server
- **WHEN** the next backup runs
- **THEN** that database is dumped without any configuration change

### Requirement: Empty database list refused
If the server lists no databases to dump, the run SHALL fail instead of snapshotting, since an unreachable server, missing client or changed socket would otherwise snapshot the previous night's dumps and report success.

#### Scenario: MariaDB unreachable
- **WHEN** the database listing returns nothing
- **THEN** the run exits with an error and no snapshot or pruning happens

### Requirement: Dumps before the snapshot
Database dumps SHALL complete before the restic snapshot is taken, and the snapshot SHALL read the dump files, never a live `/var/lib/mysql` or `/var/lib/postgresql`.

#### Scenario: Snapshot contents
- **WHEN** a snapshot is restored
- **THEN** it contains that night's dump files from the dump directories

### Requirement: Maintenance mode around the dump only
When `backup.nextcloud.enabled` is true and `occ` exists, the run SHALL put Nextcloud into maintenance mode for the database dump only and leave it before the file snapshot. Leaving it SHALL also be guaranteed by an exit trap that runs `occ` from the Nextcloud directory, so a failure at any point cannot leave the instance behind a maintenance page.

#### Scenario: Dump fails
- **GIVEN** maintenance mode was switched on
- **WHEN** a database dump fails and the script exits
- **THEN** maintenance mode is switched off again

### Requirement: Prune only after a successful backup
`restic forget --prune` with the retention in `backup.retention` (14 daily, 8 weekly, 12 monthly, 3 yearly) SHALL run only after `restic backup` succeeded, so a failed run can never prune the last good snapshot. The retention SHALL count all snapshots of the host tagged `scheduled` together, whichever paths they hold, because restic's default of one group per set of paths never expires the snapshots taken before a change to `backup.paths`. Snapshots without that tag SHALL NOT be forgotten.

#### Scenario: Backup fails
- **WHEN** `restic backup` exits with an error
- **THEN** no snapshot is forgotten or pruned

#### Scenario: Paths changed
- **GIVEN** scheduled snapshots taken before a path was added to or removed from `backup.paths`
- **WHEN** the backup runs
- **THEN** they expire under the same policy as the newer ones

#### Scenario: Snapshot taken by hand
- **GIVEN** a snapshot without the `scheduled` tag
- **WHEN** the backup runs
- **THEN** that snapshot is kept, and it does not take the place of a scheduled one

### Requirement: Scheduled by a persistent systemd timer
The backup SHALL run from `backup.timer` at `backup.schedule.on_calendar` (02:30) with a randomized delay (15 min) and `Persistent=true`, so a run missed while the host was down happens at the next boot; the schedule SHALL finish clear of the 04:00 unattended-upgrades reboot.

#### Scenario: Host down at 02:30
- **GIVEN** the host was off at the scheduled time
- **WHEN** it boots
- **THEN** the missed backup runs

### Requirement: Service units
`backup.service` and `backup-check.service` SHALL be root oneshots with `Nice=10` and idle I/O scheduling, ordered after `network-online.target` (and `mariadb.service` and `postgresql.service` for the backup), with `CacheDirectory=restic` and `RESTIC_CACHE_DIR=/var/cache/restic`, since a unit has no `HOME` and restic would otherwise run without a cache.

#### Scenario: Run through systemd
- **WHEN** the backup runs from its unit
- **THEN** restic uses `/var/cache/restic` and logs no cache warning

### Requirement: Scheduled repository verification
When `backup.check.enabled` is true the role SHALL enable `backup-check.timer` (Sunday 05:00, randomized delay, persistent), which runs `restic check --read-data-subset 5%`; when false the timer SHALL be stopped and disabled while its units stay installed.

#### Scenario: Weekly check
- **WHEN** the verification timer fires
- **THEN** restic checks the repository structure and re-reads 5 % of the pack data

### Requirement: Scripts validated before install
The role SHALL install `/usr/local/bin/backup-run` and `/usr/local/bin/backup-check` only after they pass `bash -n`.

#### Scenario: Template renders broken shell
- **WHEN** a rendered script has a syntax error
- **THEN** it is not installed and the role fails

### Requirement: Outcome reported as metrics
With `backup.metrics.enabled`, a successful backup SHALL write `backup_last_success_timestamp_seconds`, `backup_duration_seconds`, `backup_snapshots` and `backup_repository_bytes`, and a successful check `backup_check_last_success_timestamp_seconds`, to `backup.metrics.textfile_dir`, atomically (temporary file, `0644`, rename), carrying the success time as a value rather than relying on file age.

#### Scenario: Failed backup
- **WHEN** a backup run fails
- **THEN** `backup_last_success_timestamp_seconds` keeps its previous value

### Requirement: Textfile directory belongs to monitoring
The role SHALL NOT create the textfile directory; the scripts SHALL skip writing metrics when it is absent, so a host without monitoring does not fail its backups.

#### Scenario: Host without node_exporter
- **GIVEN** the textfile directory does not exist
- **WHEN** a backup completes
- **THEN** the run succeeds and no metrics file is written

### Requirement: restic from the archive
The role SHALL install restic from the Ubuntu archive. A restore SHALL use a restic release at least as new as the one that wrote the repository.

#### Scenario: Restore on a rebuilt host
- **WHEN** a repository is restored on a freshly installed host
- **THEN** the restic used is at least as new as the version that wrote it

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
