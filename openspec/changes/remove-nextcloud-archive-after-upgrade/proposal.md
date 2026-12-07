# Remove the downloaded Nextcloud archive after an upgrade

## Why

The task `Remove downloaded Nextcloud archive` in `roles/cloud/tasks/main.yml` runs before the `Upgrade Nextcloud` block, and the upgrade block downloads its own copy of the tarball to `/tmp/nextcloud-<version>.tar.bz2`. So after an upgrade the archive stays in `/tmp`, and the next run removes it and reports one change, which makes a converged host look unconverged on the run after every upgrade (seen after the 35.0.2 upgrade on `carcosa`).

## What Changes

- Remove `/tmp/{{ cloud_archive }}` after the upgrade as well, e.g. by moving the removal task after the upgrade block, or by adding a removal step to the block's `always` section (so a failed upgrade does not leave the archive either).
- The fresh-install path keeps removing the archive after its extract.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `cloud`: adds a requirement that the downloaded release archive is not left behind by either the install or the upgrade path.

## Impact

- `roles/cloud/tasks/main.yml` only. Mind ordering: the removal must stay after both extracts, and the integrity cleanup inside the upgrade block does not need the archive.
