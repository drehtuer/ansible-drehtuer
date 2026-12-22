# Tasks

## 1. Collection

- [x] 1.1 Add `community.postgresql` to `requirements.yml`, pinned like `community.mysql`, and confirm Renovate's `galaxy-collection` manager picks it up (`invoke lint` passes and the collection installs in the Dev Container) Pinned at 5.1.5, which takes psycopg2 or psycopg 3; Renovate's ansible-galaxy manager reads `requirements.yml` without configuration.

## 2. PostgreSQL in the database role

- [x] 2.1 In `roles/database`, install `postgresql`, `python3-psycopg2` and `acl` without recommends (`acl` because the PostgreSQL tasks run with `become_user: postgres`, and becoming an unprivileged user from an unprivileged connection without pipelining needs `setfacl` for Ansible's temporary files), read the packaged major, and fail below 16; add `database.postgresql` (listen addresses, port) to `defaults/main.yml` and `meta/argument_specs.yml`. Verify: `ansible-playbook --syntax-check` passes and the argument spec rejects a missing key. 26.04 packages PostgreSQL 18. The major is read from the installed `postgresql` metapackage's version (`18+290ubuntu1`); `database.postgresql.min_major` holds the 16.
- [x] 2.2 Template `/etc/postgresql/<major>/main/conf.d/99-ansible.conf` (`listen_addresses = '127.0.0.1, ::1'`, `port`, `password_encryption = scram-sha-256`) with a restart handler. Verify: the template renders in `invoke test-static`.
- [x] 2.3 Template `pg_hba.conf` in full (`local all all peer`, `scram-sha-256` for `127.0.0.1/32` and `::1/128`, nothing else) with a reload handler. Verify: the rendered file in `invoke test-static` contains no `trust` and no non-loopback address. Asserted in `tests/static.yml`, comments stripped first; a probe line for `10.0.0.0/8` made it fail.
- [x] 2.4 Document the account rule (own database; no `SUPERUSER`, `CREATEDB`, `CREATEROLE` or `REPLICATION`; `CONNECT` revoked from `PUBLIC`) in the role's defaults comment for the consuming roles to follow. Verify: the comment names the `community.postgresql` modules and `become_user: postgres`.

## 3. Backup

- [x] 3.1 Add `backup.postgresql` (`enabled`, `dump_dir: /var/backups/postgresql`) to `roles/backup/defaults/main.yml`, its argument spec, and every inventory copy of the `backup` dict (`group_vars/{production,testlab}`, `inventories/test`); add the dump directory to `backup.paths`. Verify: `invoke lint` passes.
- [x] 3.2 Extend `roles/backup/templates/backup-run.sh.j2`: list databases from `pg_database` as `postgres`, fail on an empty list, `pg_dump --format=custom` each to a `.tmp` name then rename, and `pg_dumpall --globals-only` likewise, all before the snapshot. Verify: the rendered script passes `bash -n` in `invoke test-static`. Added to `tests/static.yml`, which did not check the script before.
- [x] 3.3 Order `backup.service` after `postgresql.service` as well as `mariadb.service`. Verify: the rendered unit in `invoke test-static`.

## 4. Monitoring

- [x] 4.1 Add `monitoring.exporters.postgres` (`enabled: false`, port 9187) with the packaged `prometheus-postgres-exporter` on `127.0.0.1`, connecting over `/var/run/postgresql` as the system user `prometheus`; create the `prometheus` role with `LOGIN` in `pg_monitor` only. Verify: `invoke test-static` renders the scrape job, and `promtool check config` passes. `exporter.j2` gained optional `env` lines for `DATA_SOURCE_NAME`; the job is also in the uptime dashboard's self-report panel.
- [x] 4.2 Add `pg_up == 0` (critical, 5m) to the `services` rules. Verify: `promtool check rules` passes in the role's validation. As `PostgresDown`; `postgres` also joins `ServiceExporterDown`'s job list.
- [x] 4.3 Enable the exporter in `group_vars/production` and `group_vars/testlab`. Verify: `invoke lint` passes. The `monitoring` dict lives in `group_vars/all`, shared by both, so it is enabled there (and in `inventories/test`).

## 5. Release upgrade

- [x] 5.1 In `roles/upgrade`, before the pre-upgrade autoremove, `apt-mark manual` the running major's `postgresql-<major>` when it is installed. Verify: a check-mode run on `hastur` reports the mark. A command task skips in check mode, so the check run names the major it would mark (`item=16`) rather than reporting a change; 24.04 had already marked `postgresql-16` manual, so it was set back to auto for the test.
- [x] 5.2 After the reboot and release check, when the online `main` cluster in `pg_lsclusters` is on an older major than the newest installed: assert the auto-created `<new>/main` holds only `postgres`, `template0` and `template1` and drop it with `pg_dropcluster --stop <new> main`, run `pg_upgradecluster <old> main`, fail unless the new cluster is online and lists the old cluster's databases, and report the old cluster for manual `pg_dropcluster`. The step stays inside the block that runs only while the target release is not reached; a failure fails that run and leaves the old cluster online. Verify: a check-mode run against `hastur` (which has `upgrade.target_release`) reaches the step and skips it while `hastur` has no PostgreSQL; task 7.2 proves the full path on `hastur`.

## 6. Documentation

- [x] 6.1 Add PostgreSQL to `doc/BACKUP.adoc` (what is dumped, restore with `pg_restore`, globals first) and to the role documentation pages. Verify: `invoke docs` renders without warnings. The role documentation is the new `doc/DATABASE.adoc` (who connects how, how a role adds its database), linked from `README.adoc` and placed in the site navigation after Backup; the specs pages follow at archive.
- [x] 6.2 Write down the manual cluster move for a release upgrade whose cluster step failed: assert the new cluster empty, `pg_dropcluster --stop <new> main`, `pg_upgradecluster <old> main`, compare the database lists, drop the old cluster once services are verified. Verify: the page renders in `invoke docs`. In `doc/DATABASE.adoc`, section *Moving the cluster to a new major by hand*, which `roles/upgrade` names in its failure message.
- [x] 6.3 Run `invoke lint` and `invoke test-static`. Verify: both pass.

## 7. Verification on the hosts

- [x] 7.1 Deploy `playbooks/database.yml`, `playbooks/backup.yml` and `playbooks/monitoring.yml` to `yuggoth` (`--hosts=yuggoth`). Verify: `ss -ltn` shows 5432 on loopback only, `pg_hba.conf` matches, a backup run leaves dumps in `/var/backups/postgresql`, and `pg_up` is 1. Done on a pristine 26.04 `yuggoth`, 2026-12-21, after `site-base`, `site-platform` and `http`: PostgreSQL 18 `main` online, 5432 on `127.0.0.1` and `[::1]` only, `pg_hba.conf` as rendered, a passwordless TCP login refused (`fe_sendauth: no password supplied`). `backup.service` wrote `postgres.dump` and `globals.sql` and the snapshot holds both; `pg_up` 1, `up{job="postgres"}` 1, the `prometheus` role has LOGIN and `pg_monitor` only. With PostgreSQL stopped, `PostgresDown` went pending and `ServiceExporterDown` did not fire for `postgres`. A second run of all three playbooks reported `changed=0`.
- [x] 7.2 On `hastur`, deploy the database playbook, create a test database, then run `playbooks/upgrade.yml --tags=release-upgrade`. Verify: the cluster is online on the new major with the test database intact and the old cluster is stopped but present. Done 2026-12-22 on `hastur` rebuilt on 24.04 (`LAB_VM_RELEASE=24.04`, since `hastur` itself had moved to 26.04), with `upgrade.services_stopped` overridden to `[]` for the run (the bare guest has no Dovecot). `postgresql-16` was marked manual before the upgrade; after it, `pg_upgradecluster 16 main` left `18/main` online on 5432 with `postgres`, `rehearsal`, `template0` and `template1`, the test row intact, `16/main` down and `postgresql-16` still installed. A re-run reported "nothing to do", `changed=0`. *Not exercised:* the release upgrade created no empty `18/main` here, so the assert-and-drop path ran only as skipped; it stays guarded by its assertion.
- [x] 7.3 Deploy the same three playbooks to `carcosa` (`--hosts=production`). Verify: the same checks as 7.1, and `invoke check-drift` reports no change afterwards. Result, 2026-12-21/22:
  - **Deploy.** After #279 was merged, `database`, `monitoring` and `backup` were deployed from `main`, all `failed=0`.
  - **Checks.** PostgreSQL 18 `main` is online and listens on `127.0.0.1:5432` and `[::1]:5432` only. `pg_hba.conf` is as rendered, and a passwordless TCP login is refused. `pg_up` is 1 and Prometheus has `up{job="postgres"}` 1. `PostgresDown` is inactive, and the existing services are still active.
  - **Drift.** `check-drift` afterwards reports `changed=0` for all three.
  - **Backup.** The nightly backup of 2026-12-22 wrote `postgres.dump` and `globals.sql`, and its snapshot contains both. Adding the path changed restic's path set, so this first run found no parent snapshot, re-read every file and took 1900 s; later runs take the usual time.
  - **Check-mode fix.** The pre-deploy check-mode run failed in the PostgreSQL handlers on a host without PostgreSQL. That is fixed separately (#281).

## Workflow follow-up

- Archive the change once 7.3 is verified on `carcosa`.
- `backup` "Snapshot scope" is also modified by `add-forgejo` and `move-nextcloud-to-postgresql`. If either is archived first, copy the requirement again from the spec as it then stands before archiving this one.
- Update the `database` spec's Purpose (it names only MariaDB and Redis) when archiving.
