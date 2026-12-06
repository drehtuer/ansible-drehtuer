# Tasks

## 1. Confirm the flag

- [ ] 1.1 On a testlab host, check `prometheus-node-exporter --help` for `--collector.systemd.enable-start-time-metrics` and its default on the packaged version

## 2. Implement

- [ ] 2.1 Add the flag to the node_exporter arguments, driven from `monitoring.node_exporter`
- [ ] 2.2 Add the unit list to role defaults, `meta/argument_specs.yml`, `inventories/group_vars/all/monitoring.yml` and `inventories/test/group_vars/all/monitoring.yml`
- [ ] 2.3 Add the time-since-start panel to `uptime.json.j2` and update its description and Jinja comment
- [ ] 2.4 `invoke lint` and `invoke test` pass

## 3. Verify

- [ ] 3.1 Deploy to the testlab VM; the metric exists for every listed unit and restarting one moves it
- [ ] 3.2 Deploy to `carcosa`; push the panel query through Grafana's datasource proxy and get series
- [ ] 3.3 Open `Service uptime` in a browser and confirm the new panel draws
