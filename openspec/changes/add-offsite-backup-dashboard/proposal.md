# Add a dashboard for the off-site backup storage

## Why

The alerts say when the copy to `celaeno` has stopped or grown too large. Nothing shows how full the storage box is, which snapshots it holds, what each backup added or how long it took. The box's own free space is not measured at all.

## What Changes

- `backup-offsite` additionally records the space on the storage, what each copy added and the retention removed, and time, size, added data, duration and file counts of every snapshot.
- The space is recorded before every copy and after it, also when it fails: a full box fails the copy, and that is when the number matters.
- Grafana gets a dashboard for the storage, deployed only where the off-site copy and its metrics are enabled.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `backup`: more off-site metrics.
- `monitoring`: the dashboard.

## Impact

- `roles/backup/templates/backup-offsite.sh.j2`, `roles/monitoring` (dashboard, tasks, vars), `doc/BACKUP.adoc`.
- About six series per snapshot, so some 220 once the retention is filled.
- Each copy calls `restic stats` twice more, which reads metadata only.
- Builds on `add-offsite-backup-copy`. Deploy `backup.yml` before `monitoring.yml`, and not while a copy is running. The dashboard fills after the next copy.
