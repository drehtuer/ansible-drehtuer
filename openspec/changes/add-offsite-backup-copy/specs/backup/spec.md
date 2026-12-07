## MODIFIED Requirements

### Requirement: Local repository scope
The primary repository SHALL be local to the host (`/var/backups/restic`), covering a bad upgrade and a mistaken deletion, and the small tier — database dumps, `/home`, the host-generated secrets and the deploy stamps — SHALL additionally be copied to a restic repository off the host after each successful local backup. Nextcloud's data directory has no off-site copy other than the sync clients, by decision.

#### Scenario: Hardware loss
- **WHEN** the host's disk is lost
- **THEN** the local repository is lost with it, and the small tier is restorable from the off-site repository

#### Scenario: Local backup fails
- **WHEN** the local backup run fails
- **THEN** no off-site snapshot is taken from that run

#### Scenario: Nextcloud data
- **WHEN** an off-site snapshot is taken
- **THEN** it does not contain Nextcloud's data directory

## ADDED Requirements

### Requirement: Off-site copy stays within its quota
The off-site repository SHALL have its own retention policy, and its size SHALL be reported as a metric with an alert once it passes about 10 GB, the point at which the free target is no longer the right answer.

#### Scenario: Tier grows past the review trigger
- **WHEN** the off-site repository exceeds about 10 GB
- **THEN** an alert fires
