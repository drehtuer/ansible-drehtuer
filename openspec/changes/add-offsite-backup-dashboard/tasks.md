# Tasks

## 1. Implement

- [x] 1.1 Record the space on the storage, the change per copy and the figures of each snapshot in `backup-offsite`
- [x] 1.2 Add the dashboard, and remove it where there is no off-site copy
- [x] 1.3 Describe it in `doc/BACKUP.adoc`
- [x] 1.4 `invoke lint` and `invoke test-static` pass

## 2. Verify on the lab

- [x] 2.1 `yuggoth`: two copies with a changed file between them; the added bytes, snapshot figures and free space match what restic and `df` report
- [x] 2.2 A copy that fails still updates the space on the storage
- [x] 2.3 Every panel's query returns data through Grafana, and the panels draw in a browser
  - Verified 2026-12-26: a 20 MB file added 21.3 MB, in the snapshot's figures as in the repository's; deleting it and running again removed 21.3 MB. A copy into a missing repository failed and still updated the space; with the box unreachable the old values stayed.
  - The lab has too little history for the bars, so they were checked against a throwaway Prometheus with 30 days of made-up data.

## 3. Production

- [ ] 3.1 Once the first copy to `celaeno` has finished, deploy `backup.yml`, then `monitoring.yml`
- [ ] 3.2 After the next nightly copy every panel shows data
- [ ] 3.3 Compare *Space used* with the Hetzner console, once the box has snapshots of its own, and correct `doc/BACKUP.adoc` if `df` leaves them out
