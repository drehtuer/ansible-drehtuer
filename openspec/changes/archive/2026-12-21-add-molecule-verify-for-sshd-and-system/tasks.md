# Tasks

## 1. Implement

- [x] 1.1 Write `roles/sshd/molecule/default/verify.yml` with the `sshd -T` assertions.
- [x] 1.2 Write `roles/system/molecule/default/verify.yml` with the hosts file and blocked-module assertions. The hosts file cannot be asserted in the container: the scenario skips that task because Docker bind-mounts `/etc/hosts`. The blocked modules and the generated locales are asserted instead.
- [x] 1.3 Update the molecule section of `doc/TESTING.adoc`.
- [x] 1.4 Run `invoke lint`.

## 2. Verify

- [x] 2.1 `invoke test-molecule --role=sshd --role=system` passes, and the log shows the verify step ran (no `Missing playbook`).
- [x] 2.2 Each new assertion fails once against a deliberately broken converge (for example `PermitRootLogin yes`), then passes again. Broken in the converged container, not through the role: nine probes, each failing its own assertion and passing again once restored. A drop-in in `sshd_config.d` cannot be a probe, since the role's `sshd_config` has no `Include`. The probes caught one weak check, now fixed: `ssh-keygen -l` on a private key reads the `.pub` beside it, so the key comparison now derives the public key from the private one.
- [x] 2.3 The CI *Molecule* jobs for `sshd` and `system` pass: on the pull request (run 50886890728) and on `main` at `bebcac7`, 2026-12-21.
