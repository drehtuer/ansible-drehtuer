# Decide how, or whether, to monitor php-fpm

## Why

Service monitoring covers nginx, MariaDB, Redis, Postfix, Dovecot and RSpamd through exporters, plus end-to-end blackbox probes of every vhost, both mail protocols and both DNS servers. php-fpm, which runs Nextcloud, is the one service left out. It can be made to report pool state (active/idle processes, listen queue, `max children reached`, slow requests) through `pm.status_path`, but Ubuntu packages no exporter for it, and `roles/monitoring` installs from the archive wherever it can (Prometheus itself is the one exception, made only because the archive's build has no modern web UI).

So this is a decision first: an unpackaged exporter, a different way to read the status page, or doing without and saying so.

## What Changes

- Choose one option from `design.md` and record the decision.
- If monitoring is chosen: enable `pm.status_path` (loopback-only) in the Nextcloud pool (`roles/cloud/templates/php-fpm-pool.conf.j2`, owned by the `cloud` capability), add collection in `roles/monitoring`, and add an alert on pool saturation (`max children reached` growing, or a non-zero listen queue sustained).
- If doing without is chosen: state it in the `monitoring` spec as a deliberate non-feature, with the reason, so it is not rediscovered as a gap.

## Capabilities

### New Capabilities

None

### Modified Capabilities

None yet. Depending on the decision, a follow-up adds a requirement to `monitoring` (collection and alert, or the explicit non-feature) and to `cloud` (the status path).

## Impact

- `roles/cloud` (pool config) and `roles/monitoring` (collection, rules, possibly a dashboard panel) if implemented.
- The HTTPS probe of `cloud.<domain>` already fails when php-fpm stops answering entirely; what is missing is saturation before failure.
