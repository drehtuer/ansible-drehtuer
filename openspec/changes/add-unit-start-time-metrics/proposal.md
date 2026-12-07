# Add unit start-time metrics to the uptime dashboard

## Why

The `Service uptime` dashboard draws availability: the fraction of scrapes that found each service up over the selected range. That is the honest thing to draw from what the host collects, but it does not answer how long a unit has actually been running, or when it last restarted. node_exporter can answer that: `--collector.systemd.enable-start-time-metrics` turns on `node_systemd_unit_start_time_seconds`. It is off by default (it was in the 1.7 packaged on 24.04) and has never been tried on this host.

## What Changes

- Add `--collector.systemd.enable-start-time-metrics` to node_exporter's arguments (`roles/monitoring/templates/default/prometheus-node-exporter.j2`, driven from `monitoring.node_exporter`).
- Give the role a list of the systemd unit names to draw (e.g. `nginx`, `mariadb`, `redis-server`, `postfix`, `dovecot`, `rspamd`, `nsd`, `unbound`, `php*-fpm`), which it does not carry today and which differs from the exporter names it does carry.
- Add a panel to `roles/monitoring/templates/grafana/dashboards/uptime.json.j2` showing time since each listed unit started, and update the dashboard description (and its Jinja comment) which currently says start times are not collected.

## Capabilities

### New Capabilities

None

### Modified Capabilities

- `monitoring`: node_exporter exports unit start times and the uptime dashboard draws them.

## Impact

- `roles/monitoring` (defaults, `meta/argument_specs.yml`, node_exporter args template, uptime dashboard), `inventories/group_vars/all/monitoring.yml` and `inventories/test/group_vars/all/monitoring.yml` (the inventory dict replaces the role default, so a new key must be added to every copy).
- node_exporter restarts once on deploy.
- Ordering: do this after `verify-status-dashboards-in-browser`, so the new panel is itself checked in a browser rather than added blind.
