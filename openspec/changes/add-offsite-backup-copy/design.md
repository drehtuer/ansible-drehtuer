# Design: off-site copy of the small backup tier

## Context

The local restic repository (`/var/backups/restic`) holds everything in `backup.paths`, Nextcloud's data included. The off-site tier is meant to hold only what cannot be rebuilt from this repository or re-synced from clients: database dumps, `/home`, the host-generated secrets and the deploy stamps. restic encrypts client-side, so the storage being third-party does not matter for confidentiality. The tier grows with mail.

## Goals / Non-Goals

**Goals:**

- Survive loss of `carcosa` for the small tier.
- Keep the off-site copy within a free or cheap quota, with an automatic warning before it outgrows it.
- Make a copy that stops running visible, the same way the local backup is.

**Non-Goals:**

- An off-site copy of Nextcloud's `data/` (the sync clients are that copy, by decision in `doc/BACKUP.adoc`).
- Protection against an attacker on the host deleting the off-site copy, unless the chosen target makes it cheap.

## Decisions

- **Target (open).** Options, from `doc/BACKUP.adoc`:
  - Google Drive, 15 GB free, through restic's `rclone:` backend. Needs an OAuth token that can delete the copy and that must not be from an unpublished app (seven-day expiry).
  - OneDrive, 5 GB free, also via rclone; probably too tight to plan around.
  - Hetzner Storage Box (~4 EUR/month), SFTP natively; also supports borg.
  - Backblaze B2 (~6 USD/TB/month), native in restic; an application key without `deleteFiles` gives append-only.
  - `nyarlathotep` pulling over SSH with a forced command: free and keeps the delete credential off `carcosa`, but it is a reset-prone lab host; only as a third copy.
  Review trigger: at ~10 GB paid object storage becomes cheaper than re-scoping.
- **Second repository, not a moved one.** The local repository stays as the fast-restore tier. The off-site one is a separate restic repository with its own password (also kept outside host and repository) and its own `paths`.
- **Run after the local backup succeeds**, from the same script or a unit ordered after it, so the off-site snapshot reads the same night's dumps.
- **Own retention**, shorter than the local one, so the quota holds.

## Risks / Trade-offs

- A host credential that can write can usually delete → prefer a target with append-only keys, or document the gap as `doc/BACKUP.adoc` already does.
- The tier is about 9 GB today, 5.7 GB of it `/home/drehtuer/satisfactory-server`: just below the 10 GB alert before any history is kept. Without that directory it is about 3.3 GB → decide first whether it belongs in the off-site copy.
- rclone token expiry is silent → the staleness alert on the off-site copy is what catches it.
- The tier grows with mail → the size metric and 10 GB alert.

## Open Questions

- Which target.
- Whether the off-site run shares `backup.service` or gets its own unit and timer.
