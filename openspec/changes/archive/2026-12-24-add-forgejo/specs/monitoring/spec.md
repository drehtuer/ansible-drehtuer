# Spec Delta

## ADDED Requirements

### Requirement: Forgejo is scraped with its metrics token
When `monitoring.exporters.forgejo.enabled` is set, `prometheus.yml` SHALL have a `forgejo` job that scrapes `http://127.0.0.1:<forgejo.http_port>/metrics` with the bearer token from `forgejo.metrics.token`, read from a file mode `0640` readable by Prometheus and not written into `prometheus.yml` itself. A stopped scrape SHALL raise `ServiceExporterDown` like every other service job.

#### Scenario: Forgejo stops
- **WHEN** the Forgejo service stops
- **THEN** the `forgejo` target goes down and `ServiceExporterDown` fires after 10 minutes

#### Scenario: Host without Forgejo
- **WHEN** `monitoring.exporters.forgejo.enabled` is false
- **THEN** `prometheus.yml` has no `forgejo` job

#### Scenario: Token not in the configuration
- **WHEN** `prometheus.yml` is read
- **THEN** it references the token file and does not contain the token
