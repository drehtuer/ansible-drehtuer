## MODIFIED Requirements

### Requirement: Local repository scope
The primary repository SHALL be local to the host (`/var/backups/restic`), covering a bad upgrade and a mistaken deletion. Where `backup.offsite.enabled` is true, every snapshot tagged `scheduled`, Nextcloud's data included, SHALL additionally be copied to a second restic repository off the host.

#### Scenario: Hardware loss
- **GIVEN** the off-site copy is enabled
- **WHEN** the host's disk is lost
- **THEN** everything in `backup.paths` is restorable from the off-site repository with its own password

## ADDED Requirements

### Requirement: Off-site copy after a successful backup
`backup-offsite.service` SHALL be started by `OnSuccess=` of `backup.service` and by no timer. It SHALL run `restic copy` of the `scheduled` snapshots and then apply `backup.retention` to the off-site repository. The retention SHALL be the local one, because `restic copy` transfers every snapshot the destination lacks and would bring back each night what a shorter one had removed.

#### Scenario: Backup fails
- **WHEN** `backup.service` fails
- **THEN** no copy is started

#### Scenario: Off-site host unreachable
- **WHEN** the copy cannot reach the off-site host
- **THEN** `backup-offsite.service` fails, `backup.service` stays successful and the off-site success metric keeps its previous value

#### Scenario: Copy completed
- **WHEN** the copy has finished
- **THEN** both repositories hold the same scheduled snapshots

### Requirement: Off-site repository initialised once
The role SHALL probe the off-site repository and run `restic init --copy-chunker-params` only when restic exits with 10, "repository does not exist". Any other failure SHALL fail the role.

#### Scenario: Off-site host refuses the key
- **WHEN** the probe cannot log in
- **THEN** the role fails and no repository is created

### Requirement: Off-site credentials
The off-site repository SHALL have a password other than the local one and an SSH key used for nothing else, both vault-encrypted and written `0600` with `no_log`. The role SHALL refuse to run with the copy enabled and any of password, key, host, user or host keys empty. The connection SHALL accept only the host keys in `backup.offsite.host_keys`. Disabling the copy SHALL remove the credentials and the unit from the host and leave the repository untouched.

#### Scenario: Host key changed
- **WHEN** the off-site host presents a key that is not in the inventory
- **THEN** the copy fails without sending anything

### Requirement: Stale locks do not block a run
The backup, the copy and the verification SHALL run `restic unlock`, which removes stale locks only, before they need a repository exclusively, and SHALL wait for a lock another run holds.

#### Scenario: Copy killed by a reboot
- **GIVEN** a copy was killed and left a lock on both repositories
- **WHEN** the next backup runs
- **THEN** pruning succeeds and the copy after it completes

### Requirement: Off-site repository verified and reported
The weekly verification SHALL check the off-site repository after the local one, recording the local result first. The copy SHALL write `backup_offsite_last_success_timestamp_seconds`, `backup_offsite_duration_seconds`, `backup_offsite_snapshots` and `backup_offsite_repository_bytes`, and its verification `backup_offsite_check_last_success_timestamp_seconds`, the way the local metrics are written.

#### Scenario: Only the off-site check fails
- **WHEN** the local repository verifies clean and the off-site host is unreachable
- **THEN** the local verification metric is updated and the unit fails
