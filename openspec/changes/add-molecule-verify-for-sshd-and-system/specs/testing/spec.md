## MODIFIED Requirements

### Requirement: Molecule coverage
Molecule scenarios SHALL exist for `apt`, `cron`, `users`, `sshd`, `time`, `system` and `monitoring`. `monitoring` covers its collection half only (its Grafana tasks are skipped by tag). `monitoring`, `sshd` and `system` SHALL each have a `verify.yml` that asserts the role's end state in the container, not only its convergence.

#### Scenario: Monitoring scenario
- **WHEN** the `monitoring` scenario runs
- **THEN** it fails if Prometheus, Alertmanager or node_exporter listens on a wildcard address, a scrape target is down, a rule fails to load, or the Watchdog alert is not routed to the mail receiver

#### Scenario: sshd scenario
- **WHEN** `sshd -T` in the converged container shows root login or password authentication enabled, or a non-hybrid key exchange
- **THEN** the `sshd` scenario's verify step fails

#### Scenario: system scenario
- **WHEN** the converged hosts file does not name the FQDN first or a blocked module is missing from the modprobe configuration
- **THEN** the `system` scenario's verify step fails
