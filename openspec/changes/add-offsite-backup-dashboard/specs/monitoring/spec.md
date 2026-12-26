## ADDED Requirements

### Requirement: Off-site backup dashboard
Where `backup.offsite.enabled` and `backup.metrics.enabled` are both true, the role SHALL deploy a dashboard named after `backup.offsite.name` that shows the state and age of the last copy and verification, the space on the storage, the size of the repository and its change per copy, the duration of the local backup and of the copy, and a table of every off-site snapshot. Elsewhere the role SHALL delete it.

#### Scenario: No off-site copy
- **WHEN** `backup.offsite.enabled` is false
- **THEN** `backup.json` is absent from the dashboards directory

#### Scenario: One bar per run
- **WHEN** a copy has succeeded and none has run since
- **THEN** its change and duration are drawn once, not for every scrape until the next copy
