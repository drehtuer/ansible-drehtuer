# Tasks

## 1. Decide

- [ ] 1.1 Choose the off-host receiver and its notification channel; record the choice in `design.md`
- [ ] 1.2 Decide the ping cadence (separate webhook route vs. the 24h mail interval)

## 2. Implement

- [ ] 2.1 Add the webhook receiver and route to `alertmanager.yml.j2`, rendered only when a ping URL is set
- [ ] 2.2 Add the setting to role defaults, `meta/argument_specs.yml`, and every inventory copy of `monitoring`; the real URL as `!vault` in `inventories/group_vars/production/`
- [ ] 2.3 `invoke lint` and `invoke test` pass (`amtool check-config` validates the rendered file)

## 3. Verify

- [ ] 3.1 Deploy to `carcosa`; the service shows pings arriving on schedule
- [ ] 3.2 Stop `prometheus-alertmanager` (or block the outbound call) past the grace period and confirm the off-host notification arrives; restore and confirm it clears
- [ ] 3.3 Confirm the daily Watchdog mail still arrives
