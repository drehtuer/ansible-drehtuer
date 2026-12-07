# Tasks

## 1. Measure

- [ ] 1.1 On the testlab VM, fetch the CVE OVAL feed for its release and time `oscap` over it; record peak memory and the count of affected open CVEs by priority
- [ ] 1.2 Decide: extend `updates` or add a separate collector (see `design.md`)

## 2. Implement

- [ ] 2.1 Fetch and evaluate the CVE feed and the KEV catalogue with conditional download, change-gated evaluation, `flock`, and drop-on-failure
- [ ] 2.2 Export the open-CVE series and `*_up` health metrics; add the alert and staleness/failure rules
- [ ] 2.3 Add a table of open CVEs to `updates.json.j2`
- [ ] 2.4 Add any new settings to defaults, argument spec and every inventory copy of `monitoring`
- [ ] 2.5 `invoke lint` and `invoke test` pass; `promtool test rules` covers the filter (fires for KEV or high/critical, silent for low/medium)

## 3. Verify

- [ ] 3.1 Testlab: the metrics appear, the alert fires only for qualifying CVEs, and breaking the feed URL produces the failure alert
- [ ] 3.2 `carcosa`: deploy, check memory use during an evaluation, and review what (if anything) fires
