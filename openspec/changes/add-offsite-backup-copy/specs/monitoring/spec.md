## ADDED Requirements

### Requirement: Off-site backup alerts
Where `monitoring.alerts.backup.enabled` and `backup.offsite.enabled` are both true, the `backup` rules SHALL also contain `BackupOffsiteStale` (`stale_hours`), `BackupOffsiteMetricsMissing`, `BackupOffsiteUnverified` (`unverified_days`) and `BackupOffsiteLarge` (`offsite_max_gb`).

#### Scenario: Copy stops running
- **WHEN** no off-site copy has succeeded for longer than `stale_hours`
- **THEN** `BackupOffsiteStale` fires although the local backup is current

#### Scenario: No off-site copy
- **WHEN** `backup.offsite.enabled` is false
- **THEN** none of these rules is deployed
