# Tasks

## 1. Decide

- [ ] 1.1 Check the Nextcloud app store for a `keeweb` release compatible with the pinned Nextcloud major
- [ ] 1.2 Decide: re-enable (and whether to list it in `cloud.apps`) or drop; record the decision here

## 2. Apply

- [ ] 2.1 Re-enable: `occ app:update keeweb` if needed, then `occ app:enable keeweb`; if listing it, add `keeweb` to `cloud.apps` in all three cloud inventories and run `invoke lint`
- [ ] 2.2 Or drop: `occ app:remove keeweb`

## 3. Verify

- [ ] 3.1 `occ app:list --output=json` on `carcosa` shows `keeweb` enabled (re-enabled) or absent (dropped), and no app is left disabled without a decision
- [ ] 3.2 If `cloud.apps` changed, run `playbooks/cloud.yml` against `carcosa` twice; the second run reports no change
