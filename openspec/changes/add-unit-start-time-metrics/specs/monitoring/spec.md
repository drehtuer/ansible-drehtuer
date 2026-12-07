## ADDED Requirements

### Requirement: Unit start times are collected and drawn
node_exporter SHALL run with `--collector.systemd.enable-start-time-metrics`, and the `Service uptime` dashboard SHALL draw the time since start of each systemd unit named in the inventory, so that it answers how long a service has been running as well as how available it was.

#### Scenario: Service restarted
- **WHEN** a listed unit such as `nginx.service` restarts
- **THEN** `node_systemd_unit_start_time_seconds{name="nginx.service"}` moves to the restart time and the panel shows the shorter running time

#### Scenario: Unit not on this host
- **WHEN** a unit is not in the host's inventory list
- **THEN** the dashboard draws no row for it
