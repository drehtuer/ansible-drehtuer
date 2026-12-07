# Baseline the traffic alert thresholds

## Why

`HostEgressHigh` and `HostIngressHigh` ship with placeholder thresholds (`egress_mbit: 500`, `ingress_mbit: 800`) because the right value could not be known before the host had a traffic history. Until they are set from what normal looks like, a firing is a question rather than a finding, and a threshold far above normal never fires at all. Egress is the direction that matters: an abused relay, a compromised account and a bulk copy of the Nextcloud data directory all show up as sustained outbound traffic.

## What Changes

- Read at least a fortnight of WAN-interface throughput on `carcosa` from Prometheus (history exists since the first monitoring deploy; retention is 90 days).
- Set `monitoring.alerts.network.egress_mbit` and `ingress_mbit` from that baseline, with headroom above ordinary peaks (backups, Nextcloud sync bursts, apt) so a normal busy hour does not fire.
- Change the values in BOTH `inventories/group_vars/all/monitoring.yml` (the live values) and `roles/monitoring/defaults/main.yml`: the inventory dict replaces the role default rather than merging, so they must be kept in step. Replace the "placeholder" comments in both with a note of how the numbers were derived.
- Leave the window (`15m`) and `for: 5m` alone unless the baseline shows they are wrong.

## Capabilities

### New Capabilities

None

### Modified Capabilities

- `monitoring`: the traffic-alert requirement stops describing placeholder thresholds.

## Impact

- `inventories/group_vars/all/monitoring.yml`, `roles/monitoring/defaults/main.yml` (values and comments only).
- `roles/monitoring/templates/rules/node.rules.yml.j2`: the comment calling the thresholds placeholders.
- Applies to every host sharing `group_vars/all`; if the testlab hosts need different numbers, that is a `group_vars/production` override, which must then repeat the whole `monitoring` dict.
