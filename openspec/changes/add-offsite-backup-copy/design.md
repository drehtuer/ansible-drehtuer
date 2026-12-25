# Design: off-site copy of the backup

## Context

The local restic repository (`/var/backups/restic`) holds everything in `backup.paths`, about 336 GB. It was planned to copy only what the sync clients do not hold, to fit a free quota. A 1 TB storage box removes that limit.

## Goals / Non-Goals

**Goals:** survive the loss of `carcosa`, Nextcloud's versions and unsynced files included; make a copy that stops running visible.

**Non-Goals:** surviving the loss of the Hetzner account; a guarantee against an attacker on `carcosa` deleting the copy; a standby host.

## Decisions

- **Target: a Hetzner Storage Box, `celaeno`.** In Germany, SFTP natively, fixed price. Google Drive and OneDrive are too small and need an OAuth token that expires unnoticed; Backblaze B2 can deny deletion but is billed by size.
- **`restic copy`, not a second backup, borg or rsync.** Same snapshots, nothing read twice, blobs verified. borg would add a second format and restore procedure; rsync would carry damage and deletion over.
- **The same retention on both sides.** `copy` transfers every snapshot the destination lacks, so a shorter one there would copy and forget the same snapshots every night.
- **A unit of its own, started by `OnSuccess=`.** The copy can outlast the backup by hours and must not delay or fail it; a timer could run without a new snapshot.
- **Initialise only on restic's exit code 10** (no repository). Any other failure stops the role, so an unreachable box is never mistaken for an empty one. The code needs restic 0.17 or newer.
- **Everything about the connection in `/etc/restic/offsite-ssh-config`**, read through `sftp.command`, with the host key pinned and `BatchMode` on.
- **Account name and host vault-encrypted**: password login on a Storage Box cannot be switched off.

## Risks / Trade-offs

- `carcosa`'s key can delete the repository → the box's automatic snapshots, which are not writable over SSH.
- Server and box share a provider and an account → accepted.
- The box's snapshots use the same 1 TB → `BackupOffsiteLarge` warns at 800 GB.

## Open Questions

- Whether to give `carcosa` a sub-account confined to its directory instead of the main account.
