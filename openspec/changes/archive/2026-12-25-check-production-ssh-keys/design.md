## Context

`tests/extract-ssh-keys.sh` prints every key found in the tracked plain-text files under `inventories/`, named by its file, un-folding YAML by collapsing whitespace, and fails if it finds none. `tests/check-ssh-keys.sh` requires Ed25519, ECDSA (FIDO included) or RSA of at least 3072 bits and checks every key against the `badkeys` blocklist, refreshed on each run. The production `users.yml` is vaulted top to bottom, and inventory dicts replace rather than merge.

## Goals / Non-Goals

**Goals:**
- The keys that can log in to `carcosa` are checked by the same policy as every other key.

**Non-Goals:**
- Changing the policy itself.

## Decisions

**Option 1, the local task** (decided 2026-12-25). Option 2 would publish for good, in a public repository, which keys open `carcosa`; `tests/check-ssh-keys.sh` already withholds fingerprints for the same reason. The options were:

1. **Local task over the decrypted file.** No change to the inventory. Only runs when someone runs it, so the weekly re-check against new leak lists does not happen for these keys unless it is scheduled locally.
2. **Public keys in a plain file.** CI and the weekly schedule cover them automatically. Costs an inventory restructuring, because `users:` is one dict and a second file cannot add keys to it; the `users` role would read the keys from a second variable (for example `users_authorized_keys` — which would need the role-prefix exemption or a `users`-prefixed name) or the whole `users.yml` would become inline-vaulted rather than whole-file vaulted.

Option 2 gives the stronger guarantee; option 1 is the smaller change.

`tests/extract-ssh-keys.sh --vaulted` does the decrypting, and `invoke check-ssh-keys` always passes it. CI calls the script without it. A vaulted file that does not decrypt, or no key in any of them, is an error: the check would otherwise pass on the test keys alone.

## Risks / Trade-offs

- Decrypted inventory content must not reach the disk → it stays in a shell variable; only the extracted public keys are written to a temporary file, removed in a `finally`.
- Nobody runs the check for a long time → accepted. The runbook names it where a login key is replaced.
- Option 2 publishes which keys can log in to production. They are public keys, so this reveals no secret, but it does reveal the key comments; strip personal names or emails from comments first.
