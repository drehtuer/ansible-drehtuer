## Context

Alertmanager already routes `Watchdog` (always firing, `vector(1)`) to a dedicated receiver with `group_wait: 0s` and `group_interval`/`repeat_interval` of `watchdog_interval` (24h), mail only, `send_resolved: false`. Alerts are mailed to `root@<domain>`, which this host itself delivers.

## Goals / Non-Goals

**Goals:** an automatic alert, delivered by something other than this host, when the host or its monitoring pipeline stops.

**Non-Goals:** moving all alerting off-host; a second Prometheus.

## Decisions (open)

- **Receiver.** Options: (a) a hosted dead-man's-switch (healthchecks.io and similar; free tiers exist) pinged by an Alertmanager `webhook_configs` entry; (b) a second machine running its own check; (c) a hosted uptime monitor that also probes the public names from outside. (a) is the smallest change; (c) also closes the reachability gap.
- **Ping cadence.** A 24h `watchdog_interval` makes the detection latency up to a day plus grace. Either keep 24h for mail and give the webhook receiver its own, shorter route (Alertmanager allows several routes matching `Watchdog` with `continue: true`), or shorten both. Prefer a separate route with e.g. 5–15 min `repeat_interval` for the webhook and keep the mail daily.
- **Notification channel of the service** must reach the administrator without this host (an external mailbox, push, or SMS).

## Risks / Trade-offs

- Third-party dependency and its availability → false "host down" alerts if the service itself has an outage; acceptable.
- The ping URL is a credential → vaulted, production-only.

## Open Questions

- Which service, and whether its account belongs in this repository's documentation (no personal data in tracked files).
