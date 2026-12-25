# Repair the damaged icons in Nextcloud's Tasks app

## Why

Nextcloud's code integrity check on `carcosa` has one finding left: `INVALID_HASH` on `img/favicon-touch.png`, `img/favicon.png` and `img/tasks.png` in the app-store app `tasks`. They were re-encoded by the weekly `mogrify -strip` PNG cron job that has since been removed; core and `files_archive` were repaired at the time, this app was not. The other fault class, files left behind by upgrades (`EXTRA_FILE`) in core and the bundled apps, is closed: `integrity:check-core` and `integrity:check-app` are empty for every bundled app. A check that is always red hides the tampering it exists to catch, so the last finding has to go.

## What Changes

- Replace the three files by reinstalling `tasks` from the app store, or let its next update replace them (`occ app:update tasks`, run as `www-data` in `/var/www/nextcloud`). Tasks are stored in the CalDAV backend rather than in the app directory, but confirm that before any step that removes the app.
- Then rescan (the *Rescan* link in the admin overview, or `occ integrity:check-app tasks` followed by a full rescan) and confirm it is green.
- Deliberately NOT done: teaching `roles/cloud` to repair app-store apps. The role does not touch app-store apps, because the store replaces an app's directory whole and anything wrong there is not the role's to fix.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None (an operational fix on `carcosa`).

## Impact

- `carcosa` only; no repository change.
