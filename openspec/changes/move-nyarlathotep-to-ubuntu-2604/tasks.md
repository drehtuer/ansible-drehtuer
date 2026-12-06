# Tasks

## 1. Check before wiping

- [ ] 1.1 Confirm from Ubuntu's release notes which x86-64 microarchitecture level 26.04 requires on amd64.
- [ ] 1.2 Boot a 26.04 live image on `nyarlathotep` (USB, with someone at the machine) or otherwise prove the 26.04 kernel and userland start on an Atom D525.
- [ ] 1.3 If 26.04 cannot run there, decide between retiring the machine from `testlab_metal` and keeping it as a documented 24.04 host, and update `SKILL.md` accordingly; stop here.

## 2. Move

- [ ] 2.1 Choose in-place upgrade (the `upgrade` role with `upgrade.target_release: "26.04"` in `host_vars/nyarlathotep/`, run with `--tags release-upgrade`) or reinstall (`lab.sh reinstall-stage` then `reinstall-arm --yes-i-have-console`).
- [ ] 2.2 Perform it with a second SSH session held open where possible.

## 3. Verify

- [ ] 3.1 `lsb_release -r` on `nyarlathotep` reports 26.04 and `LAB_TARGET=metal lab.sh check` passes.
- [ ] 3.2 `LAB_TARGET=metal lab.sh snapshot` re-takes the baseline.
- [ ] 3.3 `LAB_TARGET=metal lab.sh deploy` and `lab.sh verify` pass, with the post-quantum checks no longer skipped.
