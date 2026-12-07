# Tasks

## 1. Browser check on carcosa

- [ ] 1.1 Open `https://status.drehtuer.net/` with the developer console visible; authenticate once at the basic-auth prompt and confirm Grafana's own login page appears without a second prompt (no re-prompt loop)
- [ ] 1.2 Log in to Grafana and confirm the console shows no CSP violations (`unsafe-eval`, `blob:` workers)
- [ ] 1.3 Open `Host overview` and `Logins, firewall and mail`; every panel draws data
- [ ] 1.4 Open `Service uptime`; the `state-timeline` and `bargauge` panels render (no "panel plugin not found" error) and all seven panels draw
- [ ] 1.5 Open `Updates and security notices`; tiles, the notices table (links to Ubuntu's pages) and both time series draw
- [ ] 1.6 Open `https://status.drehtuer.net/prometheus/`; the Prometheus UI loads under the same CSP and the targets and alerts pages render
- [ ] 1.7 Repeat 1.1 on `https://status.drehtuer.de/`

## 2. Close out

- [ ] 2.1 If anything failed: fix it, deploy `playbooks/monitoring.yml`, and repeat the failing step
- [ ] 2.2 Record the outcome in the archive note of this change
