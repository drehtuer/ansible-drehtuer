# Tasks

## 1. Measure

- [ ] 1.1 On `carcosa`, query the 15-minute egress and ingress rate on the WAN interface over at least 14 days, e.g. `max_over_time((rate(node_network_transmit_bytes_total{device="<wan>"}[15m]) * 8 / 1e6)[14d:5m])` and the same with `quantile_over_time(0.99, ...)`, plus the receive counterpart
- [ ] 1.2 Note what produced the peaks (backup run, Nextcloud sync, upgrades) so the chosen headroom is justified

## 2. Set the thresholds

- [ ] 2.1 Set `egress_mbit` and `ingress_mbit` in `inventories/group_vars/all/monitoring.yml` and `roles/monitoring/defaults/main.yml` to the same values
- [ ] 2.2 Replace the "placeholder" comments there and in `node.rules.yml.j2` with how the values were derived
- [ ] 2.3 `invoke lint` and the static tests pass

## 3. Verify

- [ ] 3.1 Deploy `playbooks/monitoring.yml` to `carcosa`; the rendered rule carries the new numbers and Prometheus reports the rule `health=ok`
- [ ] 3.2 Confirm against the history that the new thresholds would not have fired during the baseline period, and that `HostEgressHigh` is not firing now
