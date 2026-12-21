# Tasks

## 1. Rename

- [x] 1.1 Read the `ansible.mysql` changelog since `community.mysql` 4.3.0 for changed defaults or removed options used here. Result: MariaDB support is deprecated there (5.2.0); the target is `ansible.mariadb` 6.0.3 instead. Its `mariadb_user`, `mariadb_db` and `mariadb_query` take every option used here, with the same `login_host`, `config_file` and `column_case_sensitive` defaults
- [x] 1.2 Replace `community.mysql` with `ansible.mariadb` in `requirements.yml` and drop the Renovate `allowedVersions: '<5'` rule in `.github/renovate.json5`
- [x] 1.3 Rename all twelve `community.mysql.mysql_*` calls to `ansible.mariadb.mariadb_*` in `roles/database` (tasks and handlers), `roles/cloud` and `roles/monitoring`, and the comments naming the collection; `grep -rn community.mysql` finds nothing afterwards
- [ ] 1.4 Run `invoke lint` (ansible-lint `fqcn` must pass without exemptions)

## 2. Verify

- [ ] 2.1 Run the database role's molecule scenario (`invoke test-molecule`) or deploy `database`, `cloud` and `monitoring` to a lab guest from scratch
- [ ] 2.2 On the lab guest: `root@localhost` authenticates by socket and password, no `root@127.0.0.1`, the Nextcloud and monitoring accounts exist
- [ ] 2.3 Run `invoke check-drift` against `carcosa` and confirm the three roles report no change
