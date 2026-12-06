# Add an off-host dead man's switch

## Why

The host monitors itself and mails its own alerts through its own Postfix. A machine that is powered off, off the network, or has lost Postfix therefore reports nothing at all, and that silence is indistinguishable from a quiet week. The daily `Watchdog` mail makes the failure detectable by a human who notices it stop; it cannot make it detectable automatically. Closing that needs something off-host: a second machine, or a dead-man's-switch service that expects a periodic ping and alerts when it stops.

The same gap covers reachability: the blackbox probes run on the host and their packets never leave `lo`, so a firewall rule dropping 443 from the internet would not show. Only an off-host prober can see that.

## What Changes

- Choose an off-host receiver (see `design.md`).
- Send the `Watchdog` to it as well as by mail: an additional Alertmanager receiver (webhook) on the existing Watchdog route, firing on the same fixed interval, so the receiver expects a ping and alerts through its own channel (not this host's Postfix) when one is missed. This proves scrape, rule evaluation and Alertmanager are alive, and that the host is up and online.
- Optionally, if the chosen service offers it, an external HTTPS/SMTP check of the public names, which closes the internet-reachability gap the local probes cannot.
- Store the ping URL (it embeds a token) as an inline `!vault` value in `inventories/group_vars/production/`, so the testlab hosts never ping the production check.

## Capabilities

### New Capabilities

None

### Modified Capabilities

- `monitoring`: the Watchdog is also delivered to an off-host receiver that alerts on its absence.

## Impact

- `roles/monitoring/templates/alertmanager.yml.j2` (a receiver and route change; the Watchdog route currently has one mail receiver), defaults, argument spec, and every inventory copy of the `monitoring` dict (it replaces rather than merges).
- Outbound HTTPS from the host to the chosen service on the Watchdog interval.
- An external dependency and possibly an account; the notification channel of that service must not depend on this host (not an address delivered by this host's Postfix).
