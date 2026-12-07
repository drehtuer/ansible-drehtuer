# Design: re-measuring the spam filter

## Context

Spam is filed at delivery by a sieve keyed on `X-Spam: Yes` into `Spam`. Users move missed spam into `TrainSpam`, which trains Bayes and the local fuzzy storage. Every delivered message carries `X-Spamd-Result` with its score and symbols. `roles/monitoring` runs Prometheus with node_exporter's textfile collector and Alertmanager mailing alerts.

## Goals / Non-Goals

**Goals:**
- A periodic number: missed spam (new in `TrainSpam`) against caught spam (new in `Spam`), with scores.
- Enough to notice drift without reading mail by hand.

**Non-Goals:**
- Measuring false positives automatically (messages moved out of `Spam` are not tracked by a folder of their own).
- Changing scoring.

## Decisions

Open:

1. **Textfile collector in `roles/monitoring`.** A timer writes gauges such as `spam_filed_total{folder="TrainSpam"}` and a score histogram; Grafana shows the trend, an alert fires when the miss share rises. Continuous, but couples monitoring to the Maildir layout.
2. **Operator script.** A script that prints the counts and score distribution for a period. Simple, but only runs when someone remembers.

Count by file modification time or `Date:`/delivery time in the folder, and remember `TrainSpam` messages may also be moved out again (ham learning).

## Risks / Trade-offs

- Reading Maildirs as a monitoring user widens access to mail → read headers only, run as a user that already has access, never export content.
- Counts depend on the user actually filing; a quiet month may mean nobody filed.
