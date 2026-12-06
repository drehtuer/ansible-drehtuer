# Tasks

## 1. Decide

- [ ] 1.1 Choose the off-site target from the options in `design.md`, and record the choice and its reasons in `doc/BACKUP.adoc`.
- [ ] 1.2 Create the account/bucket/credential; vault-encrypt the credential and a new off-site repository password; keep a copy of that password outside the host and this repository.

## 2. Implement

- [ ] 2.1 Extend `roles/backup` (defaults, `meta/argument_specs.yml`) with the off-site repository, its paths, its retention and its credential, and mirror the keys into every inventory copy of `backup.yml` (production, testlab, `inventories/test`).
- [ ] 2.2 Deploy the credential `0600` with `no_log`; initialise the off-site repository once, probing first.
- [ ] 2.3 Run the off-site snapshot only after the local backup succeeded, then apply the off-site retention.
- [ ] 2.4 Write metrics for the off-site copy (last success timestamp, repository bytes) to the textfile directory.
- [ ] 2.5 Add to `roles/monitoring` a staleness alert for the off-site copy and an alert when its size passes ~10 GB.
- [ ] 2.6 Run `invoke lint` and `invoke test-static`.

## 3. Verify

- [ ] 3.1 Deploy to the lab (`yuggoth`) and confirm a snapshot appears in the off-site repository and the metrics are scraped.
- [ ] 3.2 Deploy to `carcosa`; after the next scheduled run confirm the off-site snapshot exists, the alerts load with `health=ok`, and none fire.
- [ ] 3.3 Restore one small file (a DKIM key) from the off-site repository to a scratch directory and compare it byte for byte with the live copy.
- [ ] 3.4 Update `doc/BACKUP.adoc` and the `backup` spec to reflect the implemented state.
