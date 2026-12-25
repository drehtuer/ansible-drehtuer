# Tasks

## 1. Decide

- [x] 1.1 Check the Nextcloud app store for a `keeweb` release compatible with the pinned Nextcloud major
  - Checked 2026-12-25: the store lists none for 35.0.2. The installed 0.6.29 allows Nextcloud 34 only, and its description says the app is discontinued and should no longer be used.
- [x] 1.2 Decide: re-enable (and whether to list it in `cloud.apps`) or drop; record the decision here
  - Decided 2026-12-25 by the owner: drop.

## 2. Apply

- [x] 2.1 Drop: `occ app:remove keeweb`
  - Run 2026-12-25 on `yuggoth` first, which had the same disabled 0.6.29 on Nextcloud 35.0.4, then on `carcosa`.
  - The uninstall step only sets `.kdbx` files back to the generic MIME type. The files themselves stay.

## 3. Verify

- [x] 3.1 `occ app:list --output=json` on `carcosa` shows `keeweb` absent, and no app-store app is left disabled
  - Verified 2026-12-25: `keeweb` is the only difference in the app list, `apps/keeweb` is gone and `status.php` answers 200. The eight apps still disabled all ship with Nextcloud (`core/shipped.json`).
  - Nextcloud keeps three inert `keeweb` rows (`enabled`, `installed_version`, `types`) in its app configuration.
