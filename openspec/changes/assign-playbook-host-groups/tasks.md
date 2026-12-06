# Tasks

## 1. Decide

- [ ] 1.1 Decide between per-function and per-role host groups and record the choice in the `inventories/machines.yml` header.

## 2. Implement

- [ ] 2.1 Add the groups to `inventories/machines.yml`, with `carcosa`, `yuggoth`, `hastur` and `nyarlathotep` in every group they run today.
- [ ] 2.2 Replace `hosts: all` in every `playbooks/<role>.yml` with its group.
- [ ] 2.3 Update the comments in `tasks.py`, `inventories/machines.yml` and `.claude/CLAUDE.adoc` that say every playbook is `hosts: all`.
- [ ] 2.4 Run `invoke lint`.

## 3. Verify

- [ ] 3.1 For every playbook, `ansible-playbook <playbook> --list-hosts --limit carcosa` and `--limit testlab` list the same hosts as before the change.
- [ ] 3.2 `invoke check-drift` on `production` reports no new differences.
- [ ] 3.3 `invoke run-playbook --playbook=playbooks/site.yml --hosts=yuggoth` on a lab guest runs the same roles as before.
