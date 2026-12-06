# Move nyarlathotep to Ubuntu 26.04

## Why

`nyarlathotep`, the `testlab_metal` host, runs Ubuntu 24.04 while production runs 26.04, so the one lab machine with real hardware, firmware and NIC tests a release production has left. It is also the riskiest machine in the lab to reinstall: an Atom D525 (x86-64-v1: no SSE4.2, no POPCNT), 1.9 GiB RAM, and **no console**, so an installer that does not boot strands it.

## What Changes

- Establish that Ubuntu 26.04 boots and runs on x86-64-v1 hardware before wiping anything. Ubuntu has been moving its baseline towards newer x86-64 levels; if 26.04 needs more than v1, this machine cannot follow production and the decision becomes whether to retire it from `testlab_metal` or keep it on 24.04 as an explicitly older host.
- If it boots: reinstall with `lab.sh reinstall-stage` / `reinstall-arm` (unattended 26.04 install, **unverified**, `reinstall-arm` refuses without `--yes-i-have-console`), or upgrade in place with the `upgrade` role as `carcosa` was. The in-place upgrade is the safer path on a console-less machine, since its steps are proven on `hastur` and `carcosa`.
- After the move, re-take the LVM baseline (`LAB_TARGET=metal lab.sh snapshot`), since the old snapshot is of 24.04.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This changes a lab machine, not a behavior of the repository.

## Impact

- `nyarlathotep` only; `.claude/skills/testlab/SKILL.md` (release statement, the x86-64-v1 note) and possibly `inventories/host_vars/nyarlathotep/` (an `upgrade.yml` with `target_release: "26.04"` if upgrading in place).
- Contributes to `drop-dovecot-2-3-template`, which waits until no 24.04 host is left.
