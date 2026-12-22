# Tasks

## 1. Rename

- [x] 1.1 Read the `ansible.mysql` changelog since `community.mysql` 4.3.0 for changed defaults or removed options used here. Result: MariaDB support is deprecated there (5.2.0); the target is `ansible.mariadb` 6.0.3 instead. Its `mariadb_user`, `mariadb_db` and `mariadb_query` take every option used here, with the same `login_host`, `config_file` and `column_case_sensitive` defaults
- [x] 1.2 Replace `community.mysql` with `ansible.mariadb` in `requirements.yml` and drop the Renovate `allowedVersions: '<5'` rule in `.github/renovate.json5`
- [x] 1.3 Rename all twelve `community.mysql.mysql_*` calls to `ansible.mariadb.mariadb_*` in `roles/database` (tasks and handlers), `roles/cloud` and `roles/monitoring`, and the comments naming the collection; `grep -rn community.mysql` finds nothing afterwards
- [x] 1.4 Run `invoke lint` (ansible-lint `fqcn` must pass without exemptions) Passed with `ansible.mariadb` 6.0.3 installed.

## 2. Verify

- [x] 2.1 Run the database role's molecule scenario (`invoke test-molecule`) or deploy `database`, `cloud` and `monitoring` to a lab guest from scratch Done on a pristine 26.04 `yuggoth`, 2026-12-21: `site-base`, `dns`, `database`, `http`, `cloud`, `docker`, `monitoring`. `database` and `monitoring` converge and a second run reports `changed=0`; `cloud` stops at the known `notify_push:setup` lab blocker, after all its database tasks, and its second run also reports `changed=0` up to there.
- [x] 2.2 On the lab guest: `root@localhost` authenticates by socket and password, no `root@127.0.0.1`, the Nextcloud and monitoring accounts exist `root@localhost` is `IDENTIFIED VIA unix_socket OR mysql_native_password`, `sudo mariadb` logs in by socket and every role task logs in by password; the accounts are `mariadb.sys`, `mysql`, `nextcloud`, `prometheus` and `root`, all `@localhost`.
- [x] 2.3 Run `invoke check-drift` against `carcosa` and confirm the three roles report no change Done 2026-12-22 with `ansible.mariadb` 6.0.3: `database`, `cloud` and `monitoring` all `failed=0`. No task from the collection reports a change. The only differences are the deploy stamps (the run came from a branch commit) and `cloud`'s "Remove downloaded Nextcloud archive", which found a `/tmp/nextcloud-35.0.4.tar.bz2` left on `carcosa` since the 2026-12-11 upgrade; the next real `cloud` run deletes it.
