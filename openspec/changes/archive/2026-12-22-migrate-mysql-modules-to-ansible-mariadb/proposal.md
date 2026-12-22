# Move the MySQL modules from community.mysql to ansible.mariadb

## Why

The MySQL modules moved namespace. `community.mysql` 5.x only redirects to `ansible.mysql`, and ansible-lint's `fqcn` rule then fails on every `community.mysql.*` call. The repository therefore holds `community.mysql` at 4.3.0, the last line that contains the modules themselves, and Renovate is told not to offer 5.x. That pin is a dead end: fixes land in the successor collections only.

The successor for this repository is `ansible.mariadb`, not `ansible.mysql` as first planned. `ansible.mysql` 5.2.0 deprecated MariaDB support, for removal in 6.0.0, and points MariaDB users at `ansible.mariadb`: a clone of it, from 6.0.0 on, that supports MariaDB only and names its modules `mariadb_*` instead of `mysql_*`. Every host here runs MariaDB, so moving to `ansible.mysql` would only buy time until its 6.0.0.

## What Changes

- `requirements.yml`: replace `community.mysql` 4.3.0 with `ansible.mariadb` 6.0.3 (and update its comment, which points at this change).
- Rename the twelve calls, `community.mysql.mysql_<x>` to `ansible.mariadb.mariadb_<x>`:
  - `roles/database/tasks/main.yml`: 2× `mysql_query`, 1× `mysql_user`; plus the comment mentioning "community.mysql task(s)" and its `login_host` default.
  - `roles/database/handlers/main.yml`: 2× `mysql_user`, 1× `mysql_db`.
  - `roles/cloud/tasks/main.yml`: 2× `mysql_db` (create, pre-upgrade dump), 1× `mysql_user`, 2× `mysql_query` (gpoddersync).
  - `roles/monitoring/tasks/main.yml`: 1× `mysql_user` (owned by the monitoring capability; rename only).
- `.github/renovate.json5`: drop the `community.mysql` `allowedVersions: '<5'` rule (its comment points at this change).
- No behaviour change is intended. Check the `ansible.mysql` and `ansible.mariadb` changelogs for changed defaults before renaming, in particular `column_case_sensitive` on `mysql_user` (set explicitly in `roles/cloud`), check-mode support of `mysql_query`, and `login_unix_socket` / `login_host` defaults, which the root reconciliation in `roles/database` depends on.

Not here: every MariaDB task warns that the MySQLdb connector (`python3-mysqldb`, installed by `roles/database`) is deprecated in favour of PyMySQL. The warning is the same with `community.mysql` 4.3.0, so it predates this change; moving the connector is its own step.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling-and-ci`: the "Held collection" scenario of the Renovate requirement goes; no collection is held back any more. (`self-host-renovate` carries the same requirement in its own delta, with the old scenario: whichever of the two is archived second has to drop it there.)

The `database`, `cloud` and `monitoring` behaviour must stay as specified.

## Impact

- `requirements.yml`, `.github/renovate.json5`, `roles/database`, `roles/cloud`, `roles/monitoring`.
- The dev container and CI install collections from `requirements.yml`; rebuild/re-sync after the change.
