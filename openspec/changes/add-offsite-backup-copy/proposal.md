# Add an off-site copy of the small backup tier

## Why

`roles/backup` keeps one restic repository on `carcosa`'s own disk. That answers a bad upgrade and a mistaken deletion, but not loss of the host: the repository goes with the disk. Nextcloud's data directory (334 GB) is deliberately left to the sync clients, but the small tier — the database dumps, `/home` (the Maildirs), and the secrets generated on the host that this repository does not hold (DKIM keys, `/etc/letsencrypt`, Nextcloud's `config/`) — has no copy anywhere else, and was always meant to have one. The deploy stamp that once shared this item is done (`roles/deploy_stamp`); only the off-site copy remains.

## What Changes

- Decide the off-site target. This is the open decision; the options and their ceilings are in `doc/BACKUP.adoc` ("Where it goes") and summarised in `design.md`.
- Copy the small tier — dumps, `/home`, `/var/lib/rspamd/dkim`, `/etc/letsencrypt`, `/var/www/nextcloud/config`, the deploy stamps under `/var/lib/ansible/deployed/` — to a second restic repository off the host, encrypted by restic before it leaves. Nextcloud's `data/` stays out of it.
- Give the off-site repository its own, smaller retention so it stays within the target's quota.
- Store any new credential (rclone OAuth token, B2 key, Storage Box SSH key) vault-encrypted, deployed `0600`, `no_log`.
- Report the off-site repository's size as a metric and alert when it passes ~10 GB, the point at which a free tier stops being the right answer — the trigger belongs in monitoring, not in memory.
- Extend the staleness alerting to the off-site copy, so a copy that silently stops is visible.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `backup`: the repository is no longer local-only; the small tier gains an off-site copy.

## Impact

- `roles/backup` (defaults, `meta/argument_specs.yml`, scripts, units), `inventories/group_vars/{production,testlab}/backup.yml` and `inventories/test/group_vars/all/backup.yml` (an inventory dict replaces the role default, so every copy needs the new keys).
- `roles/monitoring` (another capability): the 10 GB size alert and an off-site staleness alert alongside `BackupStale`, `BackupUnverified` and `BackupMetricsMissing`.
- `doc/BACKUP.adoc`: move the off-site tier from design to implemented and record the chosen target.
- Traps to keep in mind:
  - Google expires refresh tokens of an unpublished OAuth application after seven days, so rclone with Drive needs rclone's own client ID or a published app, or it works for a week and then stops silently.
  - The archive's `rclone` is old; exercise its Drive/OneDrive backend against the live API before relying on it.
  - A credential on `carcosa` that can write the off-site copy can also delete it (compromise with propagation). Append-only storage (a B2 application key without `deleteFiles`, or object lock) or a pull model closes that; neither is chosen yet.
  - GitHub is ruled out (Acceptable Use Policy, 100 MB file limit, public repository).
  - `nyarlathotep` is a `testlab` host that gets reset; at most a third copy, never the only off-site one.
