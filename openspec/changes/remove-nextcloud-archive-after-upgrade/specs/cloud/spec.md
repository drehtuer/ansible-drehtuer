## ADDED Requirements

### Requirement: Downloaded release archive is not left behind
After installing or upgrading Nextcloud, the role SHALL remove the release tarball it downloaded to `/tmp`, in the same run, so the run after an upgrade reports no change.

#### Scenario: Run after an upgrade
- **GIVEN** the previous run upgraded Nextcloud
- **WHEN** the role runs again
- **THEN** no archive is left to remove and the run reports no change

#### Scenario: Failed upgrade
- **WHEN** an upgrade fails after the download
- **THEN** the downloaded archive is still removed
