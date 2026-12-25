# Tasks

## 1. Decide

- [x] 1.1 Choose between a local check of the vaulted file and moving the public keys to a plain file; record it in `design.md`. The local check.

## 2. Implement

- [x] 2.1 Decrypt whole-file vaulted inventory files in `tests/extract-ssh-keys.sh --vaulted`, and pass that from `invoke check-ssh-keys`. Verified on a throwaway repository: a weak vaulted key, a wrong password and a vaulted file without a key each fail.
- [x] 2.2 Run `invoke lint` and `invoke test-static`. Verified: both pass.

## 3. Verify

- [x] 3.1 The check lists every key that can log in to `carcosa` and passes. Verified: it names `inventories/host_vars/carcosa/users.yml` for the one key in it, and all six keys pass.
