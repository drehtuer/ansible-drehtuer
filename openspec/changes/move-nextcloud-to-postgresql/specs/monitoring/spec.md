## MODIFIED Requirements

### Requirement: Service exporters are opt-in per host
Each exporter under `monitoring.exporters` SHALL be installed, configured, scraped and enabled only when its `enabled` flag is set, because an exporter for a service the host does not run is a unit that fails at every boot. nginx, postgres, redis and postfix SHALL use the packaged `prometheus-<name>-exporter`; Dovecot and RSpamd SHALL get a scrape job only, as they export metrics themselves.

#### Scenario: Host without Redis
- **WHEN** `monitoring.exporters.redis.enabled` is false
- **THEN** no redis exporter is installed and `prometheus.yml` has no `redis` job

#### Scenario: nginx stub_status
- **WHEN** the nginx exporter is enabled
- **THEN** it reads `http://127.0.0.1:8080/stub_status`, which `roles/http` must serve as `http.stub_status`

#### Scenario: Former mysqld exporter
- **GIVEN** a host that ran the mysqld exporter
- **WHEN** the role runs after this change
- **THEN** `prometheus-mysqld-exporter` is removed and `prometheus.yml` has no `mysqld` job

### Requirement: Service alert rules
The `services` rules SHALL alert on a stopped scrape of any service job (`ServiceExporterDown`, warning, 10m), on `nginx_up`, `pg_up`, `redis_up` or `postfix_up` at zero (critical, 5m), on a failed Redis background save, on a Postfix deferred queue above `alerts.services.deferred_queue` (50), and on Dovecot authentication failures above `auth_failures_per_minute` (30). `WireGuardDown` SHALL be rendered only when the wireguard collector is enabled.

#### Scenario: nginx stopped, exporter alive
- **WHEN** nginx stops but its exporter keeps answering
- **THEN** `NginxDown` goes pending and `ServiceExporterDown` stays inactive

#### Scenario: PostgreSQL stopped, exporter alive
- **WHEN** PostgreSQL stops but its exporter keeps answering
- **THEN** the alert on `pg_up` goes pending and `ServiceExporterDown` stays inactive

## REMOVED Requirements

### Requirement: The MariaDB exporter authenticates through the unix socket
**Reason**: MariaDB is removed, so there is nothing for the mysqld exporter to watch.
**Migration**: "The PostgreSQL exporter authenticates by peer over the socket" watches the remaining database server. The `prometheus@localhost` MariaDB account goes with the server.
