## ADDED Requirements

### Requirement: A stopped service is reported
`ServiceNotRunning` SHALL fire as a warning for every system service in `alerts.services.units` that has not been running for `alerts.services.down_for` (10m), whether it failed, was stopped, was disabled or no longer exists. Prometheus and Alertmanager SHALL NOT be listed, since neither can report itself; the Watchdog covers them.

#### Scenario: Restart
- **WHEN** a service is down for less than `down_for`
- **THEN** no alert fires

#### Scenario: Stopped and disabled
- **WHEN** a listed unit is stopped and disabled, so that systemd no longer lists it
- **THEN** `ServiceNotRunning` fires naming it

#### Scenario: node_exporter down
- **WHEN** node_exporter does not answer
- **THEN** `TargetDown` fires and `ServiceNotRunning` does not

### Requirement: Containers and user units are watched too
The `services` collector SHALL export `service_up` for every Docker container in `textfile.services.containers` and every enabled unit in `textfile.services.user_units`, which node_exporter cannot see, and `ServiceNotRunning` SHALL fire on it after the same `down_for`.

#### Scenario: Container behind a guarded vhost
- **WHEN** the Grafana container is stopped while nginx goes on answering 401 for its name
- **THEN** `ServiceNotRunning` fires naming the container

#### Scenario: Runner not enabled yet
- **WHEN** a user unit is set up but not enabled
- **THEN** the collector leaves it out and no alert fires

#### Scenario: Collector stopped
- **WHEN** the `services` collector's output is missing or more than 10 minutes old
- **THEN** `ServicesCollectorStale` fires

## MODIFIED Requirements

### Requirement: Textfile collectors run on timers and write atomically
Each collector under `monitoring.textfile` (fail2ban, packetfilter, nsd, wireguard, spamhaus, updates, services) SHALL run only when enabled, as root from a oneshot service on a systemd timer (`OnBootSec=2min`, its own interval), writing `<name>.prom` in the node_exporter textfile directory via a temporary file renamed into place. After deploying, the role SHALL run a collector whose output is missing or whose script changed.

#### Scenario: Scrape during a run
- **WHEN** node_exporter is scraped while a collector is writing
- **THEN** it reads the previous complete file, never a partial one

#### Scenario: Script updated
- **WHEN** a collector script changes in a deploy
- **THEN** the collector runs once during the deploy, so no stale result is served until the next timer
