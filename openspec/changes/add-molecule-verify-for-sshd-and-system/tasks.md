# Tasks

## 1. Implement

- [ ] 1.1 Write `roles/sshd/molecule/default/verify.yml` with the `sshd -T` assertions.
- [ ] 1.2 Write `roles/system/molecule/default/verify.yml` with the hosts file and blocked-module assertions.
- [ ] 1.3 Update the molecule section of `doc/TESTING.adoc`.
- [ ] 1.4 Run `invoke lint`.

## 2. Verify

- [ ] 2.1 `invoke test-molecule --role=sshd --role=system` passes, and the log shows the verify step ran (no `Missing playbook`).
- [ ] 2.2 Each new assertion fails once against a deliberately broken converge (for example `PermitRootLogin yes`), then passes again.
- [ ] 2.3 The CI *Molecule* jobs for `sshd` and `system` pass.
