# Deploy the lab through playbooks/site.yml

## Why

`playbooks/site.yml` is the repository's dependency order, but `lab.sh deploy` without arguments still runs its own `PLAYBOOKS` array (`.claude/skills/testlab/lab.sh`): `system apt users sshd time cron firewall fail2ban dns database docker http cloud mail imap spam analytics monitoring`. That array is the order `site.yml` was derived from and corrected away from: it runs `fail2ban` eighth, before `http` and `imap` have created the log files its jails watch, so the service is left dead on every lab deploy; and it omits `pro`, `nsd`, `wireguard`, `fail2ban_ui` and `backup`. The order lives in two places, and the one a lab deploy uses is the wrong one.

## What Changes

- `lab.sh deploy` with no arguments runs `invoke run-playbook --playbook=playbooks/site.yml --hosts="$HOST"`; with arguments it still runs the named playbooks, one at a time, in the order given.
- The `PLAYBOOKS` array is removed. The lockout check after `sshd`, `users` or `firewall` fails (is the host still reachable over SSH?) is kept for named runs and applied once after a failed `site.yml` run.
- `VERIFY_UNITS` and the port lists are reviewed against what `site.yml` now deploys (for example `nsd`, `wireguard`, the `fail2ban_ui` container), so `verify` checks the roles the deploy added.
- `SKILL.md` and `doc/TESTING.adoc` describe `site.yml` as the deploy order.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: the lab deploy uses the repository's build order.

## Impact

- `.claude/skills/testlab/lab.sh`, `.claude/skills/testlab/SKILL.md`, `doc/TESTING.adoc`.
- A full `site.yml` run on a lab guest still stops at `occ notify_push:setup` (`openspec/changes/sign-lab-certificates-with-local-ca/`), which is the end of `site-web` — so until that is fixed, `lab.sh deploy` stops there instead of continuing past `cloud` as the array did. Decide whether `deploy` should continue to the remaining stages after a failed stage (run the six `site-*.yml` stages one by one) so the rest of the stack is still exercised.
