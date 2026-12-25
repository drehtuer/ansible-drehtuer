# Validate the alert rules in CI, not only on the host

## Why

`roles/monitoring` runs `promtool check rules`, `promtool check config` and `amtool check-config` as `validate:` steps, so a bad file is never installed, but that check happens at deploy time on the target. The static tests (`tests/static.yml`, `invoke test-static`) already render every template from `inventories/test` without a host; running promtool over the rendered rules would catch a broken rule before it reaches any host, at almost no cost.

`promtool test rules` goes further: it unit-tests an alert expression against synthetic series, which is the only offline way to catch a rule that parses but can never fire. That class of fault is real here: a draft probe rule named a blackbox metric that does not exist, and `NsdZoneNotPropagated` depends on PromQL vector matching (`!= on(zone) group_left()`) that would produce no result at all, silently, if wrong. Both were caught only by running these tools by hand. An alert that can never fire is the same silent failure as a fail2ban filter watching the wrong unit.

## What Changes

- Make `promtool` available wherever the static tests run: the Dev Container and CI share the `ansible` build container image, so either add promtool to that image or download a pinned release in the toolchain step. Use the same version and checksums as `monitoring.prometheus.version` / `checksums`, so CI checks with the promtool the host runs (a skew between the two is what validates a configuration the server then refuses). Renovate already tracks that version.
- After the static render, run `promtool check rules` on every rendered `*.rules.yml`, and `promtool check config` on the rendered `prometheus.yml` with the rendered rules where its `rule_files` glob expects them.
- Add `promtool test rules` unit tests (e.g. under `roles/monitoring/tests/` or `tests/promtool/`) for the non-obvious expressions, each tested in both directions (fires on the fault, silent on the healthy case): at least `NsdZoneNotPropagated`, `ServedCertificatesDisagree`, `KernelOutdated` (quiet while a reboot is pending), `SecurityNoticeUnpatched` (30h and the severity split), and the Spamhaus failure rules.
- Optionally `amtool check-config` on the rendered `alertmanager.yml` (needs amtool in the image as well).

## Capabilities

### New Capabilities

None

### Modified Capabilities

None declared here. The behaviour belongs to the static tests and CI (`tooling-and-ci`); when this change is implemented, add a requirement there that rendered alert rules pass `promtool check rules` and `promtool test rules` offline. The `monitoring` role itself is unchanged.

## Impact

- `tests/static.yml` and/or `tasks.py` (`test_static`), `.github/workflows/` (CI job), `.devcontainer/` or the shared build container (promtool), new rule-test files.
- Trap: rules render conditionally. `zones.rules.yml` exists only where `monitoring.textfile.nsd.enabled` is set, and its DNSSEC rule (`NsdSignaturesExpiringSoon`) only where `nsd.dnssec.enabled` is; `inventories/test` has DNSSEC off, so that branch is checked only if the job renders the template a second time with it on (the static tests already render some templates once per branch). The same applies to `probes`, `spamhaus`, `updates`, `backup` and the conditional `WireGuardDown` rule.
- Prometheus annotations use Go templating that shares Jinja's delimiters, so tests must run on the rendered output, never on the `.j2` files.
