## Context

`updates.sh.j2` downloads `com.ubuntu.<codename>.usn.oval.xml.bz2` with `curl --time-cond`, evaluates it with `oscap` only when the feed, `/var/lib/dpkg/status` or the running kernel changed, holds a `flock` on its cache directory, and drops cached results when an evaluation fails. Rules wait 30h and split severity by Canonical's rating.

## Goals / Non-Goals

**Goals:** an alert when an installed package has a known, serious, unfixed vulnerability, so a manual mitigation can be considered.

**Non-Goals:** alerting on every open CVE; automatic mitigation.

## Decisions

- **Filter:** affected AND installed AND (`priority` in {high, critical} OR in KEV). Everything else may appear on the dashboard but never alerts.
- **Reuse the collector's caching discipline** for both new feeds; a failed evaluation emits an explicit `*_up 0` instead of stale results, so "no open CVE" is never claimed on a failure.
- **Separate collector vs. extend `updates`:** extending keeps one lock and one schedule; a separate collector isolates the larger memory peak. Decide after measuring the CVE feed's evaluation cost on the testlab VM.
- **No `for: 30h` wait** for this alert: there is no automatic path to wait for. A short `for` to ride out a single bad evaluation is enough.

## Risks / Trade-offs

- Memory peak of evaluating the CVE feed on the production host → measure first; schedule less often if needed.
- An alert that cannot be resolved by patching stays firing until the fix ships → the annotation must say the response is a mitigation decision, and a silence via `amtool` (with a comment and expiry) is the documented way to acknowledge it.

## Open Questions

- Whether "priority high" alone is too noisy on the current release; check the count on the testlab VM before choosing.
