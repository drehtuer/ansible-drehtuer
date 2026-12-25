## MODIFIED Requirements

### Requirement: Refuse to run without credentials
Before installing or initialising anything, the role SHALL fail unless `backup.password` is non-empty. A repository created with an empty password cannot be repaired afterwards.

#### Scenario: Missing repository password
- **GIVEN** `backup.password` is empty
- **WHEN** the backup role runs
- **THEN** it fails before restic is installed or a repository is created

### Requirement: Credentials on disk
The role SHALL write the repository password to `backup.password_file`, `root:root 0600` inside the `0700` directory `/etc/restic`, with `no_log`, and the scripts SHALL pass it by file (`RESTIC_PASSWORD_FILE`) and never on a command line. The role SHALL remove the former MariaDB client credential file.

#### Scenario: Drift check
- **WHEN** `invoke check-drift` runs the backup playbook with `--diff`
- **THEN** the repository password appears neither in the output nor in `log/ansible.log`

#### Scenario: Leftover MariaDB credential
- **GIVEN** `/etc/restic` still holds the MariaDB client credential file
- **WHEN** the role runs
- **THEN** the file is removed

### Requirement: Snapshot scope
Each run SHALL snapshot every existing path in `backup.paths`: the PostgreSQL dump directory, `/home`, `/var/lib/rspamd/dkim`, `/etc/letsencrypt`, Nextcloud's `config` and `data` directories, Forgejo's data directory `/var/lib/forgejo` where Forgejo runs, and on production the Valheim world `/srv/valheim/config/worlds_local`, but not the Valheim server's own zip backups. A listed path that does not exist SHALL be skipped and logged; if none exists the run SHALL fail.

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

### Requirement: Dumps before the snapshot
Database dumps SHALL complete before the restic snapshot is taken, and the snapshot SHALL read the dump files, never a live `/var/lib/postgresql`.

#### Scenario: Snapshot contents
- **WHEN** a snapshot is restored
- **THEN** it contains that night's dump files from the dump directory

### Requirement: Service units
`backup.service` and `backup-check.service` SHALL be root oneshots with `Nice=10` and idle I/O scheduling, ordered after `network-online.target` (and `postgresql.service` for the backup), with `CacheDirectory=restic` and `RESTIC_CACHE_DIR=/var/cache/restic`, since a unit has no `HOME` and restic would otherwise run without a cache.

#### Scenario: Run through systemd
- **WHEN** the backup runs from its unit
- **THEN** restic uses `/var/cache/restic` and logs no cache warning

## REMOVED Requirements

### Requirement: Every database is dumped
**Reason**: MariaDB is removed, so there is nothing left for `mariadb-dump` to dump.
**Migration**: "Every PostgreSQL database is dumped" covers every database on the host, Nextcloud's included. MariaDB dumps taken before the switch stay in the restic snapshots until retention prunes them.

### Requirement: Empty database list refused
**Reason**: It guarded the MariaDB listing, which no longer exists.
**Migration**: "Empty PostgreSQL database list refused" applies the same guard to PostgreSQL.
