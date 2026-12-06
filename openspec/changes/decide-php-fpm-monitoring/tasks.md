# Tasks

## 1. Decide

- [ ] 1.1 Choose an option from `design.md` and record the decision and reason in this change
- [ ] 1.2 Write the follow-up spec delta: a `monitoring` requirement for the chosen collection and alert, or a `SHALL NOT` non-feature

## 2. Implement (if monitoring is chosen)

- [ ] 2.1 Enable `pm.status_path` on the Nextcloud pool in `roles/cloud`, reachable only locally
- [ ] 2.2 Add the collector or exporter, behind an `enabled` flag in `monitoring`, in role defaults, argument spec and every inventory copy of the `monitoring` dict
- [ ] 2.3 Add an alert on pool saturation and, if useful, a panel on the uptime or host dashboard
- [ ] 2.4 `invoke lint` and `invoke test` pass

## 3. Verify

- [ ] 3.1 Testlab: metrics appear, and a load test (or lowering `max_children`) makes the saturation alert go pending
- [ ] 3.2 `carcosa`: deploy, the metrics are scraped, no alert fires at rest, the status path is not reachable from off-host
