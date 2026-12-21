# Tasks

## 1. Collection

- [ ] 1.1 Add `community.postgresql` to `requirements.yml`, pinned like `community.mysql`, and confirm Renovate's `galaxy-collection` manager picks it up (`invoke lint` passes and the collection installs in the Dev Container)

## 2. PostgreSQL in the database role

- [ ] 2.1 In `roles/database`, install `postgresql`, `python3-psycopg2` and `acl` without recommends (`acl` because the PostgreSQL tasks run with `become_user: postgres`, and becoming an unprivileged user from an unprivileged connection without pipelining needs `setfacl` for Ansible's temporary files), read the packaged major, and fail below 16; add `database.postgresql` (listen addresses, port) to `defaults/main.yml` and `meta/argument_specs.yml`. Verify: `ansible-playbook --syntax-check` passes and the argument spec rejects a missing key.
- [ ] 2.2 Template `/etc/postgresql/<major>/main/conf.d/99-ansible.conf` (`listen_addresses = '127.0.0.1, ::1'`, `port`, `password_encryption = scram-sha-256`) with a restart handler. Verify: the template renders in `invoke test-static`.
- [ ] 2.3 Template `pg_hba.conf` in full (`local all all peer`, `scram-sha-256` for `127.0.0.1/32` and `::1/128`, nothing else) with a reload handler. Verify: the rendered file in `invoke test-static` contains no `trust` and no non-loopback address.
- [ ] 2.4 Document the account rule (own database; no `SUPERUSER`, `CREATEDB`, `CREATEROLE` or `REPLICATION`; `CONNECT` revoked from `PUBLIC`) in the role's defaults comment for the consuming roles to follow. Verify: the comment names the `community.postgresql` modules and `become_user: postgres`.

## 3. Backup

- [ ] 3.1 Add `backup.postgresql` (`enabled`, `dump_dir: /var/backups/postgresql`) to `roles/backup/defaults/main.yml`, its argument spec, and every inventory copy of the `backup` dict (`group_vars/{production,testlab}`, `inventories/test`); add the dump directory to `backup.paths`. Verify: `invoke lint` passes.
- [ ] 3.2 Extend `roles/backup/templates/backup-run.sh.j2`: list databases from `pg_database` as `postgres`, fail on an empty list, `pg_dump --format=custom` each to a `.tmp` name then rename, and `pg_dumpall --globals-only` likewise, all before the snapshot. Verify: the rendered script passes `bash -n` in `invoke test-static`.
- [ ] 3.3 Order `backup.service` after `postgresql.service` as well as `mariadb.service`. Verify: the rendered unit in `invoke test-static`.

## 4. Monitoring

- [ ] 4.1 Add `monitoring.exporters.postgres` (`enabled: false`, port 9187) with the packaged `prometheus-postgres-exporter` on `127.0.0.1`, connecting over `/var/run/postgresql` as the system user `prometheus`; create the `prometheus` role with `LOGIN` in `pg_monitor` only. Verify: `invoke test-static` renders the scrape job, and `promtool check config` passes.
- [ ] 4.2 Add `pg_up == 0` (critical, 5m) to the `services` rules. Verify: `promtool check rules` passes in the role's validation.
- [ ] 4.3 Enable the exporter in `group_vars/production` and `group_vars/testlab`. Verify: `invoke lint` passes.

## 5. Release upgrade

- [ ] 5.1 In `roles/upgrade`, before the pre-upgrade autoremove, `apt-mark manual` the running major's `postgresql-<major>` when it is installed. Verify: a check-mode run on `hastur` reports the mark.
- [ ] 5.2 After the reboot and release check, when the online `main` cluster in `pg_lsclusters` is on an older major than the newest installed: assert the auto-created `<new>/main` holds only `postgres`, `template0` and `template1` and drop it with `pg_dropcluster --stop <new> main`, run `pg_upgradecluster <old> main`, fail unless the new cluster is online and lists the old cluster's databases, and report the old cluster for manual `pg_dropcluster`. The step stays inside the block that runs only while the target release is not reached; a failure fails that run and leaves the old cluster online. Verify: a check-mode run against `hastur` (which has `upgrade.target_release`) reaches the step and skips it while `hastur` has no PostgreSQL; task 7.2 proves the full path on `hastur`.

## 6. Documentation

- [ ] 6.1 Add PostgreSQL to `doc/BACKUP.adoc` (what is dumped, restore with `pg_restore`, globals first) and to the role documentation pages. Verify: `invoke docs` renders without warnings.
- [ ] 6.2 Write down the manual cluster move for a release upgrade whose cluster step failed: assert the new cluster empty, `pg_dropcluster --stop <new> main`, `pg_upgradecluster <old> main`, compare the database lists, drop the old cluster once services are verified. Verify: the page renders in `invoke docs`.
- [ ] 6.3 Run `invoke lint` and `invoke test-static`. Verify: both pass.

## 7. Verification on the hosts

- [ ] 7.1 Deploy `playbooks/database.yml`, `playbooks/backup.yml` and `playbooks/monitoring.yml` to `yuggoth` (`--hosts=yuggoth`). Verify: `ss -ltn` shows 5432 on loopback only, `pg_hba.conf` matches, a backup run leaves dumps in `/var/backups/postgresql`, and `pg_up` is 1.
- [ ] 7.2 On `hastur`, deploy the database playbook, create a test database, then run `playbooks/upgrade.yml --tags=release-upgrade`. Verify: the cluster is online on the new major with the test database intact and the old cluster is stopped but present.
- [ ] 7.3 Deploy the same three playbooks to `carcosa` (`--hosts=production`). Verify: the same checks as 7.1, and `invoke check-drift` reports no change afterwards.

## Workflow follow-up

- Archive the change once 7.3 is verified on `carcosa`.
- `backup` "Snapshot scope" is also modified by `add-forgejo` and `move-nextcloud-to-postgresql`. If either is archived first, copy the requirement again from the spec as it then stands before archiving this one.
- Update the `database` spec's Purpose (it names only MariaDB and Redis) when archiving.
