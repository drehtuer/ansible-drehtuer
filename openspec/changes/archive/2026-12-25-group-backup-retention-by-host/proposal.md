# Count backup retention per host, not per set of paths

## Why

`restic forget` groups snapshots by host and paths unless told otherwise, and applies the retention policy to each group separately. Every change to `backup.paths` therefore starts a new group, and the old group is frozen: with no newer snapshots in it, nothing in it ever expires. `carcosa` has five such groups, and the current policy removes none of its 46 snapshots. Files deleted long ago, and the MariaDB dumps, would stay in the repository indefinitely.

## What Changes

- `backup-run` calls `restic forget` with `--group-by host`, so the policy covers all snapshots of the host whatever paths they hold.
- It also passes `--tag scheduled`, the tag the script gives its own snapshots. Grouped by host alone, a snapshot taken by hand of a single path could be kept as that day's snapshot in place of the full one. Snapshots taken by hand are never expired automatically.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `backup`: "Prune only after a successful backup" also says which snapshots the retention counts.

## Impact

- `roles/backup/templates/backup-run.sh.j2`, the comment in `roles/backup/defaults/main.yml`, `doc/BACKUP.adoc`.
- **The first backup after the deploy deletes snapshots for good.** A dry run on `carcosa` on 2026-12-25 keeps 24 snapshots and removes 22: the dailies of 2026-08-23, 2026-08-30, 2026-09-06 to 2026-09-21 and 2026-12-08 to 2026-12-11. It frees about 0.7 GiB of 334 GiB. The list moves on by a day with every nightly run, so repeat the dry run right before the deploy.
- MariaDB dumps stay in the snapshots that are kept until those expire in turn.
- Verified on `yuggoth`, then on `carcosa`. No maintenance window. Deploy outside the nightly run at 02:30.
