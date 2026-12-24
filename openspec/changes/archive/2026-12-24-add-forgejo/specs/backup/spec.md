# Spec Delta

## MODIFIED Requirements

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
