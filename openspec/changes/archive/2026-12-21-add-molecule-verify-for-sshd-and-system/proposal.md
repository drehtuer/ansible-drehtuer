# Add molecule verify playbooks for sshd and system

## Why

Only the `monitoring` scenario has a `verify.yml`; the other six prove convergence and idempotence alone. Most of them have little end state a container can meaningfully interrogate (`apt`, `cron`, `time`, `users`), but `sshd` and `system` do, and their failures are the expensive kind: an `sshd` that silently allows root login or passwords, or a hosts file that misnames the machine. A scenario without `verify.yml` reports `verify: Missing playbook` and still passes, which is how a documented check can go unrun.

## What Changes

- `roles/sshd/molecule/default/verify.yml`: assert from `sshd -T` that `permitrootlogin no`, `passwordauthentication no` and `kbdinteractiveauthentication no`; that `kexalgorithms` contains only the hybrids (`mlkem768x25519-sha256` first where `ssh -Q kex` lists it, then `sntrup761x25519-sha512@openssh.com`); and that the host keys in use are the deployed ones. Lift these from `lab.sh verify` where they overlap rather than writing them twice differently.
- `roles/system/molecule/default/verify.yml`: assert that the blocked kernel modules cannot load (`modprobe --dry-run` runs `install /bin/false`) and that the configured locales were generated. The `/etc/hosts` lines cannot be asserted there: the scenario skips that task, because Docker bind-mounts `/etc/hosts` into the container.
- Each assertion is shown to fail against a deliberately broken input once before it is trusted.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `sshd` and `system` scenarios verify their end state.

## Impact

- Two new `verify.yml` files; `doc/TESTING.adoc` (the scenario description). No role changes.
- Exact assertions should be checked against `openspec/specs/sshd/spec.md` and `openspec/specs/system/spec.md` when written.
