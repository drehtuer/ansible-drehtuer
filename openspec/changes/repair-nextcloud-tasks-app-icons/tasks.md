# Tasks

## 1. Repair

- [ ] 1.1 Check whether a newer `tasks` release is available; if so, `occ app:update tasks` replaces the files
- [ ] 1.2 Otherwise reinstall `tasks` from the app store, after confirming its data (CalDAV) survives the reinstall
- [ ] 1.3 Confirm the three PNGs now match: `occ integrity:check-app tasks` reports nothing

## 2. Verify

- [ ] 2.1 Rescan from the admin overview (or `Checker::runInstanceVerification()`) and confirm the overview shows no integrity finding
- [ ] 2.2 `occ integrity:check-core` and `occ integrity:check-app --all` both report nothing
