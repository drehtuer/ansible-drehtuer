## ADDED Requirements

### Requirement: Space on the off-site storage reported
With `backup.metrics.enabled`, `backup-offsite` SHALL write `backup_offsite_storage_size_bytes`, `backup_offsite_storage_used_bytes` and `backup_offsite_storage_free_bytes` before the copy and again on every exit, a failed one included. Failing to measure the space SHALL NOT fail the copy.

#### Scenario: Copy fails
- **GIVEN** the storage still answers
- **WHEN** a copy fails
- **THEN** the space metrics are updated and the success metrics keep their previous values

#### Scenario: Storage unreachable
- **WHEN** the storage does not answer
- **THEN** the space metrics keep their previous values

### Requirement: Change per copy reported
A successful copy SHALL write `backup_offsite_added_bytes`, what it added to the repository, and `backup_offsite_removed_bytes`, what the retention then removed. Where the size before the copy cannot be read, both SHALL be left out and the copy SHALL run.

#### Scenario: Retention removes a snapshot
- **WHEN** a copy has succeeded and the retention removed data
- **THEN** the repository grew by the added bytes less the removed bytes

### Requirement: Off-site snapshots reported
For each snapshot in the off-site repository a successful copy SHALL write `backup_offsite_snapshot_timestamp_seconds` and, where restic stored a summary in it, `_size_bytes`, `_added_bytes`, `_duration_seconds`, `_files_new` and `_files_changed`, labelled `snapshot`.

#### Scenario: Snapshot expired
- **WHEN** the retention removes a snapshot from the off-site repository
- **THEN** its series are no longer written
