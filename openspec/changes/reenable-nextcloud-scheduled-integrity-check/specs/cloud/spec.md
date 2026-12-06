## MODIFIED Requirements

### Requirement: Scheduled integrity check is configurable
`integrity.config.php` SHALL set `integrity.check.scheduled` from `cloud.nextcloud.integrity_check_scheduled`, which is `true`, so Nextcloud's nightly `CheckCodeIntegrityJob` re-checks the installation and notifies the admins when the result changes. The integrity check SHALL also remain available on demand from the admin overview and `occ integrity:check-core` / `integrity:check-app`.

#### Scenario: Nightly job enabled
- **GIVEN** `cloud.nextcloud.integrity_check_scheduled` is `true`
- **WHEN** the nightly background job runs
- **THEN** the code integrity check runs and finishes, and no `cron.php` process is left running into the next night

#### Scenario: Nightly job disabled
- **GIVEN** `cloud.nextcloud.integrity_check_scheduled` is `false`
- **WHEN** the nightly background job runs
- **THEN** no code integrity check is started by it
