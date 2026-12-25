## MODIFIED Requirements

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
