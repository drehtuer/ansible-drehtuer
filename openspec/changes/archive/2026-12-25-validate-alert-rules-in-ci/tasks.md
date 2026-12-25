# Tasks

The checks are `invoke test-alerts` and a CI job of their own rather than part of `test-static`, which promises to need no network. promtool is downloaded by `tests/alerts.yml` itself, so neither image changes.

## 1. Tooling

- [x] 1.1 Provide promtool in the Dev Container and CI at `monitoring.prometheus.version`, checksum-verified, from one place both use
- [x] 1.2 Confirm `devcontainer exec --workspace-folder . promtool --version` and the CI runner report that version

## 2. Static checks

- [x] 2.1 After rendering, run `promtool check rules` on every rendered rule file and `promtool check config` on the rendered `prometheus.yml`
- [x] 2.2 Render the rule templates for each conditional branch, including `nsd.dnssec.enabled: true`, so every rule is checked at least once
- [x] 2.3 Make a deliberately broken rule fail `invoke test-alerts` locally, then revert

## 3. Rule unit tests

- [x] 3.1 Add `promtool test rules` files for `NsdZoneNotPropagated`, `ServedCertificatesDisagree`, `KernelOutdated`, `SecurityNoticeUnpatched` and the Spamhaus failure rules, each firing on the fault and silent on the healthy case
- [x] 3.2 Run them from `invoke test-alerts` and in CI

## 4. Verify

- [x] 4.1 The linters, `invoke test-static` and `invoke test-alerts` pass locally in the Dev Container; the molecule scenarios, unaffected since no role changed, pass in CI
- [x] 4.2 The CI run on the PR runs the new checks and is green
