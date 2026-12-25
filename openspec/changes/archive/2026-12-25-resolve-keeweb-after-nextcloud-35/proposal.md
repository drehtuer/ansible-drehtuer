# Drop KeeWeb after the Nextcloud 35 upgrade

## Why

`occ upgrade` from 34.0.5 to 35.0.2 on `carcosa` disabled the app-store app `keeweb`, because it has no release compatible with Nextcloud 35. The other app-store apps came through enabled. KeeWeb has been off since, and a disabled app nobody decided about is state the repository does not describe.

## What Changes

KeeWeb is dropped: removed from `carcosa` with `occ app:remove keeweb`. The app is discontinued, and no release for Nextcloud 35 exists. `cloud.apps` stays as it is, since KeeWeb was never listed there.

The role deliberately does not manage unlisted app-store apps, so this is a single command by hand and not a change to the role.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None.

## Impact

- `carcosa`'s Nextcloud app state. `.kdbx` files no longer open in the browser; they stay in place and sync as before.
- The Nextcloud note in `.github/renovate.json5`, which pointed at this change.
