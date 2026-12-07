# Re-enable or drop KeeWeb after the Nextcloud 35 upgrade

## Why

`occ upgrade` from 34.0.5 to 35.0.2 on `carcosa` disabled the app-store app `keeweb`, because it has no release compatible with Nextcloud 35. The other app-store apps came through enabled. KeeWeb has been off since, and a disabled app nobody decided about is state the repository does not describe.

## What Changes

A decision, then one of:

- **Re-enable**: once a KeeWeb release compatible with the pinned Nextcloud major appears, run `sudo -u www-data php occ app:enable keeweb` in `/var/www/nextcloud` (an update may be needed first: `occ app:update keeweb`). Optionally add `keeweb` to `cloud.apps` so a rebuilt host gets it; adding it only makes sense if a compatible release exists, because an id with no compatible release fails the run.
- **Drop**: remove it with `occ app:remove keeweb` and leave `cloud.apps` as it is. KeeWeb is not in `cloud.apps` today, so no inventory change is needed.

The role deliberately does not manage unlisted app-store apps, so nothing here happens automatically.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. If `keeweb` is added to `cloud.apps`, that is an inventory change within the existing "Listed apps are installed and enabled" requirement of `cloud`.

## Impact

- `carcosa`'s Nextcloud app state; possibly `cloud.apps` in `inventories/group_vars/production/cloud.yml`, `inventories/group_vars/testlab/cloud.yml` and `inventories/test/group_vars/all/cloud.yml` (keep all three in step).
