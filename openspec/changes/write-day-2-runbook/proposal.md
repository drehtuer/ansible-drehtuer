# Write a day-2 operations runbook

## Why

There is no runbook for routine and emergency operations beyond what is implicit in the roles. Several procedures have been performed without being written down, and each has a non-obvious ordering that cost time to discover. The specs record the constraints next to the thing they explain, but none of it is a procedure anyone could follow under pressure.

## What Changes

A new page `doc/RUNBOOK.adoc` (added to the Antora navigation in `tasks.py`'s `antora_nav`), with one section per procedure, each giving the steps in order, the commands (`invoke` tasks first), how to tell it worked, and how to back out:

- **Rotate the vault password** — `ansible-vault rekey` over every inline `!vault` value and every whole-file vault in `inventories/` and every `*.aes256` file (`roles/sshd/files/`, `roles/spam/files/nginx/`, `roles/nsd/files/dnssec/`); `vault/secret.txt` replaced locally only, never committed.
- **Rotate a compromised user or mail password** — the account's hash in the vaulted `host_vars/carcosa/users.yml`, then `playbooks/users.yml`; for the htpasswd-protected vhosts, their vaulted files.
- **Restore a host from scratch** — points at `doc/BACKUP.adoc` for the restore order (which is rehearsed by `openspec/changes/rehearse-backup-restore/`); the traps that `spam`, `cloud` and `http` generate a missing DKIM key, `config.php` or `/etc/letsencrypt` and report success, so those must be restored *before* the role runs.
- **Add a second host** — inventory entry, `connection.yml`, `generate_keys.sh <host>` for its SSH host keys, group membership, `site.yml`.
- **Renew or replace host SSH keys** — `roles/sshd/scripts/generate_keys.sh`, commit the `.aes256` files, `playbooks/sshd.yml`, update clients' `known_hosts`, keep a second session open.
- **Rotate a TSIG secret** — two-ended with no rollover: the secondary operator's console must be updated at the same time or transfers stop, and a green `playbooks/nsd.yml` run does not prove transfers still work; check the secondaries' serials afterwards (see `openspec/specs/nsd/spec.md`).
- **Roll a DNSSEC key** — the new DS must be published in the parent *before* the old key stops being served, or the zone goes bogus rather than unsigned (see `openspec/specs/nsd/spec.md`).
- **Rotate DKIM keys** — three steps, not one edit: add the selectors and run `spam`, publish the records in `nsd.zones` alongside the old ones and wait for the secondaries, only then move `spam.dkim.sign`; retire the old selector afterwards (see `openspec/specs/spam/spec.md`).
- **Seed the RSpamd Bayes classifier from an imported corpus** — `rspamd-train-bulk`; never re-run a bulk seed to chase a shortfall (see `openspec/specs/spam/spec.md` and `openspec/specs/imap/spec.md`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `documentation`: the documentation includes a day-2 runbook.

## Impact

- New `doc/RUNBOOK.adoc`; `tasks.py` (`antora_nav` order); `README.adoc` (page list).
- Each section should be checked against the owning role's spec when written, since the specs are the source of the constraints.
