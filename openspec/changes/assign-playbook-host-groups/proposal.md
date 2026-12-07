# Give each playbook a host group

## Why

Every playbook targets `hosts: all`. The inventory has had `production` and `testlab` groups since the second host arrived, but the playbooks were never regrouped. What keeps a run off the wrong machine is `invoke run-playbook` refusing to run without `--hosts` — a guard, not a fix. It matters once a host exists that should *not* run every role (for example one that does no mail, spam or IMAP): today nothing in a playbook says which hosts it is for.

## What Changes

- Each `playbooks/<role>.yml` names the group (or groups) of hosts that role belongs on instead of `all`.
- Groups describing what a host *does* (for example a mail-serving group) are added to `inventories/machines.yml` where a role does not belong on every host; `carcosa` and the lab hosts are members of all of them today, so no current run changes.
- `playbooks/site.yml` and its stages compose with the per-playbook `hosts:` directly, so a `site.yml` run on a host only applies the roles whose groups contain it.
- `invoke run-playbook` keeps requiring `--hosts` (it still separates production from the lab); its help text and the comments in `tasks.py` and `inventories/machines.yml` that say "every playbook is `hosts: all`" are updated.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `host-build`: playbooks target role-specific groups instead of `all`.

## Impact

- `playbooks/*.yml` (the `hosts:` line of every playbook, `upgrade.yml` and `valheim.yml` included), `inventories/machines.yml`, `tasks.py` (docstring and constants comment), `.claude/CLAUDE.adoc` (repo layout bullet), `.claude/skills/testlab/` (`lab.sh deploy` passes `--hosts=<host>`, unaffected).
- Open decision: whether the groups are per function (`mail_hosts`, `web_hosts`, ...) or per role. Per function is fewer groups; per role is the most precise. Decide before editing.
- Risk: a host left out of a group silently skips that role, and `site.yml` reports success. Verify with `ansible-playbook --list-hosts` per playbook.
