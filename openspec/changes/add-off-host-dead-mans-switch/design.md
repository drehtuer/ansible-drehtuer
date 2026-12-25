## Context

Alertmanager already routes `Watchdog` (always firing, `vector(1)`) to a dedicated receiver with `group_wait: 0s` and `group_interval`/`repeat_interval` of `watchdog_interval` (24h), mail only, `send_resolved: false`. Alerts are mailed to `root@<domain>`, which this host itself delivers.

## Goals / Non-Goals

**Goals:** an automatic alert, delivered by something other than this host, when the host or its monitoring pipeline stops.

**Non-Goals:** moving all alerting off-host; a second Prometheus; probing the public names from outside (healthchecks.io only receives pings, so the reachability gap in the proposal stays open).

## Decisions

- **Receiver: healthchecks.io**, free plan (20 checks, 100 log entries each), pinged by an Alertmanager `webhook_configs` entry. The success ping accepts `POST`, which is what Alertmanager sends, so nothing sits in between. A second machine would need its own upkeep, and a hosted uptime monitor would not show that Prometheus and Alertmanager work.
- **Separate route, every 5 minutes** (`watchdog_ping_interval`), placed before the mail route with `continue: true`; the mail keeps its own 24h route. Period 5 minutes and grace 15 minutes at the service means a report about 20 minutes after the last ping, and a reboot stays quiet.
- **`repeat_interval` is 1s on that route.** Alertmanager evaluates it only once per `group_interval`. Measured with 0.28.1: with both set to the same value a ping was skipped, because the previous one was marginally too young; with a shorter value every tick pinged. Alertmanager logs a warning about the combination, which is harmless.
- **The daily mail is checked every 5 minutes** (`group_interval`), with `repeat_interval` still 24h. It had both at 24h and skipped mails for the reason above; `carcosa`'s log showed a 48h gap. A 1s repeat, as on the ping route, would have mailed on every reload instead.
- **The URL lives in a file** (`url_file`, `root:prometheus` 0640), because `alertmanager.yml` is world-readable. The variable is `monitoring_watchdog_ping_url`, outside the `monitoring` dict, which `group_vars/all` replaces wholesale; the same shape as `spam_dqs_key`.
- **Notification channel of the service** must reach the administrator without this host: not an address in a domain it serves. The account and its channel are not recorded here (personal data).

## Risks / Trade-offs

- Third-party dependency and its availability -> false "host down" alerts if the service itself has an outage; acceptable. Pings failing also raises `AlertmanagerNotificationsFailing`, by mail.
- The ping URL is a credential -> vaulted, production-only.
- healthchecks.io stores the body of each ping: the Watchdog's labels and annotations, and Alertmanager's own URL. No other alert is routed there.
- healthchecks.io answers 200 for a check that does not exist, so a wrong URL is invisible from the host. Only the service's own ping log proves it, which is why task 3.1 looks there.
