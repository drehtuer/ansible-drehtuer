# Tasks

## 1. Decide

- [ ] 1.1 Choose between a local check of the vaulted file and moving the public keys to a plain file; record it in `design.md`.

## 2. Implement

- [ ] 2.1 Option 1: add the local task to `tasks.py`, writing the extracted keys to a temporary file and running `tests/check-ssh-keys.sh` on it.
- [ ] 2.2 Option 2: move the `carcosa` authorized keys into a plain-text inventory file (comments without personal data), adapt `roles/users` and its argument spec, keep everything else vaulted.
- [ ] 2.3 Run `invoke lint` and `invoke test-static`.

## 3. Verify

- [ ] 3.1 The check lists every key that can log in to `carcosa` and passes.
- [ ] 3.2 Option 2: the *SSH public keys* job of `security.yml` names the production file; `invoke check-drift --playbook=playbooks/users.yml` shows no change on `carcosa`.
