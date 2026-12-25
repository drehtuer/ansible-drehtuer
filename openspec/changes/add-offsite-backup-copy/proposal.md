# Add an off-site copy of the backup

## Why

`roles/backup` keeps one restic repository on `carcosa`'s own disk. That answers a bad upgrade and a mistaken deletion, but not loss of the host: the repository goes with the disk.

## What Changes

- Copy every scheduled snapshot, Nextcloud's data included, with `restic copy` to a second repository on `celaeno`, a Hetzner Storage Box (1 TB), over SFTP on port 23 after each successful local backup.
- Give that repository its own password and host-only SSH key, vault-encrypted, deployed `0600` with `no_log`, and pin the box's host key.
- Apply the local retention there as well, verify it weekly, and report its age, size and last verification as metrics with alerts.
- Remove stale restic locks before pruning and checking: a copy killed by a reboot leaves one on the local repository too, which would otherwise fail the next backup's pruning.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `backup`: the repository is no longer local-only.
- `monitoring`: alerts for the off-site copy.

## Impact

- `roles/backup`, `roles/monitoring` (rules and one threshold), every inventory copy of `backup` and `monitoring`, `tests/static.yml`, `doc/BACKUP.adoc`.
- `.claude/skills/testlab/lab.sh seed-offsite`: an SFTP-only account on `yuggoth` stands in for the box, so no production credential reaches the lab.
- Verified on `yuggoth`, then on `carcosa`. No maintenance window, but the first copy moves about 336 GB; start it in the morning, clear of the 04:00 reboot. An interrupted copy resumes.
- On `carcosa`, `backup.yml` runs before `monitoring.yml`, and only after the public key is installed on the box: the role fails when it cannot reach it.
