## MODIFIED Requirements

### Requirement: Log files are created by other roles
The role SHALL NOT create the log files its file-backed jails read: `/var/log/nginx/error.log` and `access.log` come from the `http` role and `/var/log/dovecot.log` from the `imap` role. A missing log file SHALL skip only the jail that reads it, never stop fail2ban as a whole, and the skipped jail SHALL be started by the first run of the role after its log exists.

#### Scenario: Host without nginx logs
- **GIVEN** the `http` role has not yet run on the host
- **WHEN** the `fail2ban` role runs
- **THEN** fail2ban is active with every jail whose log exists, and `nginx-http-auth` and `nginx-404` are reported as skipped

#### Scenario: Logs appear later
- **GIVEN** fail2ban runs with the nginx jails skipped
- **WHEN** the `http` role has created the nginx logs and the `fail2ban` role runs again
- **THEN** `fail2ban-client status` lists all configured jails

## ADDED Requirements

### Requirement: fail2ban running after every run
Every run of the role SHALL end with `fail2ban.service` enabled and active and answering `fail2ban-client ping`, and SHALL fail if it is not, so a fail2ban that died at start is never reported as a successful deploy.

#### Scenario: Service dead from an earlier run
- **GIVEN** fail2ban failed to start on a previous run and nothing in its configuration has changed since
- **WHEN** the role runs
- **THEN** fail2ban is started, or the run fails with the service's error
