# Alert on stopped services

## Why

`SystemdUnitFailed` fires for a unit in the `failed` state only. A service that is stopped cleanly, disabled, or never came back after a reboot is `inactive`, and nothing reports it unless it has an exporter or a probe: cron, Docker, php-fpm, rsyslog, unattended-upgrades and the Nextcloud push daemon had neither. Docker containers and the Forgejo runners, which run under a user's own systemd, are not in node_exporter's unit list at all, and the probes of `status`, `f2b` and `valheim` expect nginx's 401, so they stay green with the container behind them stopped.

## What Changes

- A list of the system services that must run, `monitoring.alerts.services.units`, and one `ServiceNotRunning` warning for each, after `down_for` (10 minutes), so that a restart does not alert.
- A textfile collector, `services`, that reports whether the expected containers and user units run, with the same alert over it and `ServicesCollectorStale` for the collector itself.
- What only production runs is in `monitoring_extra_units` and `monitoring_extra_containers` in `inventories/group_vars/production/monitoring.yml`.

A new service has to be added to the list by hand. Taking every enabled unit instead does not work: several that Ubuntu enables never stay active, `open-vm-tools` and `snapd` among them.

## Capabilities

### New Capabilities

None

### Modified Capabilities

- `monitoring`: a stopped service is reported, whatever stopped it.

## Impact

- `roles/monitoring` (rules, collector, defaults, argument spec) and every inventory copy of the `monitoring` dict.
- Verified on `yuggoth`, then on `carcosa`. No maintenance window: Prometheus reloads its rules.
- `forgejo-runner-molecule` is set up but not enabled until Forgejo has the repository it serves, and is watched from the moment it is enabled.
