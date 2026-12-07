# Derive the CI molecule matrix from the scenarios

## Why

Molecule covers seven roles (`apt`, `cron`, `users`, `sshd`, `time`, `system`, `monitoring`); the others are blocked for concrete reasons recorded in `doc/TESTING.adoc` (netfilter and Docker-in-Docker for `firewall`, `docker`, `fail2ban_ui`; real certificates and cross-service traffic for the service roles; a reboot for `upgrade`), and that table stays the one place to update when a scenario is added. The one avoidable gap is in CI: `invoke test-molecule` discovers scenarios from `roles/*/molecule/*/molecule.yml`, but the matrix in `.github/workflows/test.yml` is a hand-kept list, so a new scenario runs locally and silently not in CI until someone remembers the second edit.

## What Changes

- A small job in `.github/workflows/test.yml` discovers the roles with a scenario (the same glob `tasks.py`'s `molecule_roles()` uses, ideally by calling it) and emits them as JSON; the *Molecule* job takes its matrix from that output with `fromJSON`.
- The hand-kept `role:` list is removed, and the note "add the role to the matrix too" disappears from `doc/TESTING.adoc`.
- The workflow stays within the repository's workflow rules: SHA-pinned actions, `persist-credentials: false`, `contents: read`, and no event data written to `$GITHUB_OUTPUT` (the role names come from the checkout, not the event).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: CI runs every discovered molecule scenario.

## Impact

- `.github/workflows/test.yml`, `doc/TESTING.adoc`; `actionlint` and `zizmor` must stay clean.
