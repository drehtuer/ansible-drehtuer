# Spec Delta

## ADDED Requirements

### Requirement: Artifact Keeper is scraped as a service
When `monitoring.exporters.artifact_keeper.enabled` is set, Prometheus SHALL scrape Artifact Keeper's metrics listener on `127.0.0.1` as a service job, so that `ServiceExporterDown` covers it like the other service jobs.

#### Scenario: Service stopped
- **WHEN** the Artifact Keeper backend stops for more than 10 minutes
- **THEN** `ServiceExporterDown` fires for the `artifact_keeper` job

#### Scenario: Host without Artifact Keeper
- **WHEN** the flag is not set
- **THEN** `prometheus.yml` has no `artifact_keeper` job
