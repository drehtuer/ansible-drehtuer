# Measure how much spam the filter misses

## Why

The scoring in `roles/spam/files/rspamd/groups.conf` (Bayes weight 7.0) and `multimap.conf` (two sender patterns at 3.0) was chosen from one review of the mail on `carcosa`. Nothing re-measures it, so the next drift will only be found the way the last one was: by someone noticing and reading a month of mail by hand. `roles/monitoring` scrapes RSpamd for throughput and actions, which says how much mail was flagged, not how much *should* have been. Only the user's own filing knows that: a message moved by hand into `TrainSpam` is spam the filter missed, one in `Spam` is spam it caught.

## What Changes

- Add a measurement over the Maildir: per period, count messages that arrived in `TrainSpam` (missed) versus `Spam` (caught), and the score each carried, read from the `X-Spamd-Result` header every message already has.
- Where it lives is open (see design.md): a Prometheus textfile collector in `roles/monitoring` (with an alert or a dashboard panel on the miss rate), or a script deployed by `roles/spam` or `roles/imap` that an operator runs.
- Optionally also report the score distribution of the missed mail, which is what showed the Bayes ceiling last time (misses clustering just below `add_header` = 6).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None until the home is decided. If it becomes a `spam` tool, add a delta requirement here; if it becomes a monitoring collector, the delta belongs to the `monitoring` capability's owner and this change only references it.

## Impact

- One of `roles/monitoring`, `roles/spam`, `roles/imap`; reads users' Maildirs (`imap.conf.maildir`), so it needs read access to them and must not expose message content, only counts and scores.
