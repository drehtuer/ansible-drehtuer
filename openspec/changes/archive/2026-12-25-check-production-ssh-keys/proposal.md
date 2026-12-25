# Check the production SSH keys for leaks and strength

## Why

`.github/workflows/security.yml` and `invoke check-ssh-keys` only see SSH public keys in plain-text inventory files. `inventories/host_vars/carcosa/users.yml` is vaulted whole, so CI checks the testlab keys and the fake test key and nothing that can log in to `carcosa`.

## What Changes

One of two ways (see `design.md`):

- **A local check of the vaulted file**: an `invoke` task (or a flag on `check-ssh-keys`) that decrypts with `ansible-vault view`, collapses and matches the keys the way `tests/extract-ssh-keys.sh` does into a temporary file, and runs `tests/check-ssh-keys.sh` on that file. It must be a file, not a pipe: the script reads its input twice. The temporary file holds public keys only, but is removed afterwards all the same.
- **Move the public keys out of the vault**: public keys are not secret, so the `authorized_keys` entries move from the vaulted `users.yml` into a plain file CI can read, and the existing workflow covers them with no new code. The account names and anything else private stay vaulted.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling-and-ci`: the production SSH keys are covered by the key policy check.

## Impact

- Option 1: `tasks.py`, possibly `tests/extract-ssh-keys.sh` (to accept a file argument). Runs locally only, since it needs the vault password.
- Option 2: `inventories/host_vars/carcosa/users.yml` split into a vaulted part and a plain part; check `roles/users`' argument spec and the replace-not-merge rule (the `users:` dict cannot simply be split across two files — the keys need a separate variable or a structure that merges). Runs in CI and weekly.
