# Move the lab VMs to Ubuntu 26.04

## Why

`carcosa` runs Ubuntu 26.04, but `.claude/skills/testlab/vm.sh` still defaults both guests to 24.04 (`DEFAULT_RELEASE=24.04` for `yuggoth` and `hastur`; override `LAB_VM_RELEASE`). The default lab guest therefore tests a release production has left: every 26.04-only branch (the post-quantum settings, the Dovecot 2.4 template, the separate `promtool` package) is only exercised when someone remembers the override.

## What Changes

- `vm.sh`: `yuggoth` defaults to 26.04. The header comment ("both track production") and the forward-compatibility example are rewritten to match.
- `hastur`: moves to 26.04 as well. The 24.04 -> 26.04 upgrade has been rehearsed on it and production has made it, so no 24.04 guest is kept; `upgrade.target_release` stays "26.04" (`inventories/host_vars/hastur/upgrade.yml`), and the role stops at "target already reached" until it is raised to the next LTS.
- `.claude/skills/testlab/SKILL.md` and `doc/TESTING.adoc`: the statements that both guests run 24.04, "the release production runs", are corrected.
- Verification is a from-scratch build of a pristine 26.04 guest with `playbooks/site.yml`. A 26.04 guest has already been given every playbook in `lab.sh`'s list: all converged except `cloud`, which fails at `occ notify_push:setup` (the known lab blocker, see `openspec/changes/sign-lab-certificates-with-local-ca/`; on 26.04 the push daemon also reported `Redis(Incompatible type - "Response type not string compatible." (value was nil))`, not yet followed up). A full `site.yml` run reaching the end is `openspec/changes/prove-site-playbook-end-to-end/`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: the default lab guest runs the release production runs.

## Impact

- `.claude/skills/testlab/vm.sh`, `.claude/skills/testlab/SKILL.md`, `doc/TESTING.adoc`.
- Unblocks `openspec/changes/drop-dovecot-2-3-template/`, together with the molecule and `nyarlathotep` moves (`move-molecule-images-to-ubuntu-2604`, `move-nyarlathotep-to-ubuntu-2604`), since the lab guests are 24.04 hosts too.
