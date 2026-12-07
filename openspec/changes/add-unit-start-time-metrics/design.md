## Context

`node_systemd_unit_start_time_seconds{name="<unit>.service"}` exists only with the flag set. The systemd collector is already enabled explicitly through `monitoring.node_exporter.collectors: [systemd]`. The uptime dashboard is rendered from inventory flags so that it never promises a series no exporter produces.

## Goals / Non-Goals

**Goals:** show per-unit time since start for the services this host runs; keep the dashboard's "only series that exist" property.

**Non-Goals:** alerting on restarts (a restart is not a fault by itself; `SystemdUnitFailed` already covers failure).

## Decisions

- **Where the unit list comes from.** Options: (a) a new `monitoring.node_exporter.units` list in inventory; (b) derive it from `monitoring.exporters.*.enabled` with a name map in `vars/main.yml`. (b) keeps one switch per service but the exporter set is not the service set (php-fpm, nsd, unbound have no exporter). Prefer (a), filtered in the panel query with `name=~"(<units>)\\.service"`.
- **Flag only, no extra collector filtering.** The start-time metric is one series per unit already reported by the systemd collector; cardinality does not change materially.

## Risks / Trade-offs

- The flag name or default may differ in the node_exporter packaged on 26.04 → read `prometheus-node-exporter --help` on the host before writing the template.
- A templated unit like `php8.x-fpm` changes name across releases → match by regex, not literal.

## Open Questions

- Exact unit list for `carcosa` versus the testlab hosts.
