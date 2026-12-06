# Open status.<domain> in a browser

## Why

Grafana at `status.<domain>` is deployed and every automated check passes: nginx answers 401 without credentials, exactly one CSP header is sent carrying `'unsafe-eval'` and `blob:`, and every dashboard expression returns series when pushed through Grafana's own datasource proxy. None of that proves the interface draws. Two of this vhost's failure modes are visible only in a browser, and both are handled only by reasoning and header inspection, never seen:

- a re-prompt loop if the basic-auth `Authorization` header reaches Grafana (the vhost clears it with `proxy_set_header Authorization "";`);
- a blank page if the CSP is too strict for Grafana's JavaScript (the vhost widens it with `'unsafe-eval'` and `worker-src blob:`).

The `Service uptime` dashboard adds a third reason: it is the first here to use the `state-timeline` and `bargauge` panel types, and a panel type Grafana does not recognise renders as an error, where a wrong query merely renders empty. The same CSP trap has already shipped green twice in this repository (`roles/monitoring`, `roles/analytics`).

## What Changes

- No code change expected. A manual browser check of `status.drehtuer.net` and `status.drehtuer.de` on `carcosa`, with the developer console open.
- If something does not draw, the fix becomes part of this change (most likely in `roles/monitoring/templates/nginx/monitoring.conf.j2` or a dashboard template) and is redeployed and rechecked.

## Capabilities

### New Capabilities

None

### Modified Capabilities

None (verification of existing `monitoring` behaviour).

## Impact

- `carcosa` only; no inventory or role change unless the check finds a fault.
- `add-unit-start-time-metrics` should follow this check, not precede it, since a panel added blind is exactly what this check exists to catch.
