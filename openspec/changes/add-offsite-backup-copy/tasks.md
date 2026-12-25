# Tasks

## 1. Decide

- [x] 1.1 Choose the off-site target and record it in `design.md` and `doc/BACKUP.adoc`
- [x] 1.2 Generate the key and the repository password, vault-encrypted
- [ ] 1.3 `invoke keepass-sync --apply`, so both are also in KeePass

## 2. Implement

- [x] 2.1 Extend `roles/backup` with the off-site repository and mirror the keys into every inventory copy of `backup.yml`
- [x] 2.2 Deploy the credentials `0600` with `no_log`; initialise the repository once, probing first
- [x] 2.3 Copy after a successful backup, apply the retention, verify weekly, write metrics
- [x] 2.4 Alerts for a stale, unverified, missing and oversized off-site copy
- [x] 2.5 `invoke lint` and `invoke test-static` pass

## 3. Verify on the lab

- [x] 3.1 `yuggoth`: the off-site repository holds the same snapshots as the local one, a second playbook run changes nothing, and the alerts load with `health=ok`
- [x] 3.2 Nextcloud's data, its config and the database dumps restored from the off-site repository alone equal the originals
- [x] 3.3 An unreachable box or a changed host key fails the copy and not the backup; a failed backup starts no copy; a killed copy blocks neither the next copy nor the next backup

## 4. Production

- [ ] 4.1 Enable automatic snapshots on `celaeno` and install the public key there
- [ ] 4.2 Set `backup.offsite.enabled: true` for production; deploy `backup.yml`, then `monitoring.yml`
- [ ] 4.3 Start the first copy in the morning; confirm it completes and that the next scheduled run copies on its own
- [ ] 4.4 Restore a DKIM key from `celaeno` to a scratch directory and compare it with the live one
- [ ] 4.5 Confirm the alerts load with `health=ok` and none fires, and record the state in `doc/BACKUP.adoc`
