# Alert on vulnerabilities that have no fix yet

## Why

The `updates` textfile collector reports Ubuntu Security Notices that still apply, but a notice is published together with its fix, so by construction it only sees vulnerabilities that can already be patched. A vulnerability with no fix yet (the kernel half of nginx2root was one) is invisible to it, and that is exactly the case where the response is a manual mitigation (blocking a module, disabling a feature) rather than waiting for unattended-upgrades.

Canonical's CVE-based OVAL feed (`com.ubuntu.<codename>.cve.oval.xml.bz2`, beside the USN feed at `https://security-metadata.canonical.com/oval`) also lists open CVEs with Ubuntu's priority, and CISA's Known Exploited Vulnerabilities (KEV) catalogue says which CVEs are being exploited in the wild.

## What Changes

- Extend the `updates` collector (or add a sibling collector) to evaluate the CVE OVAL feed with `oscap`, using the same fetch-if-changed / evaluate-if-changed / `flock` / drop-on-failure scheme as the USN feed.
- Fetch the CISA KEV catalogue (JSON) on the same conditional-download basis.
- Export open CVEs that affect an installed package, labelled with CVE id, Ubuntu priority and whether the CVE is in KEV.
- Alert only on an open CVE that affects an installed package AND is Ubuntu priority high or critical OR in the KEV catalogue. Ubuntu always carries hundreds of open low and medium CVEs; alerting on all of them would never resolve and would be ignored.
- Add staleness/failure alerts for the new feeds, matching `SecurityFeedStale` and `SecurityNoticesUnknown`.
- Add the open CVEs to the `Updates and security notices` dashboard.

## Capabilities

### New Capabilities

None

### Modified Capabilities

- `monitoring`: the updates collector also reports unfixed, high-impact CVEs, with an alert.

## Impact

- `roles/monitoring/templates/textfile/updates.sh.j2` (or a new collector), `templates/rules/updates.rules.yml.j2`, `templates/grafana/dashboards/updates.json.j2`, defaults, argument spec and every inventory copy of `monitoring`.
- More memory and disk: the USN evaluation already peaks near 1 GB and the feed is about 50 MB unpacked; the CVE feed is larger. Measure before deploying to `carcosa`.
- Outbound HTTPS to `security-metadata.canonical.com` (already used) and to CISA.
