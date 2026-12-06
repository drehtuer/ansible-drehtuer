# Move the MySQL modules from community.mysql to ansible.mysql

## Why

The MySQL modules moved namespace. `community.mysql` 5.x only redirects to `ansible.mysql`, and ansible-lint's `fqcn` rule then fails on every `community.mysql.*` call. The repository therefore holds `community.mysql` at 4.3.0, the last line that contains the modules themselves, and Renovate is told not to offer 5.x. That pin is a dead end: fixes and MariaDB support land in `ansible.mysql` only.

## What Changes

- `requirements.yml`: replace `community.mysql` 4.3.0 with `ansible.mysql` at a current release (and update its comment, which points at this change).
- Rename the twelve calls:
  - `roles/database/tasks/main.yml`: 2× `mysql_query`, 1× `mysql_user`; plus the comment mentioning "community.mysql task(s)" and its `login_host` default.
  - `roles/database/handlers/main.yml`: 2× `mysql_user`, 1× `mysql_db`.
  - `roles/cloud/tasks/main.yml`: 2× `mysql_db` (create, pre-upgrade dump), 1× `mysql_user`, 2× `mysql_query` (gpoddersync).
  - `roles/monitoring/tasks/main.yml`: 1× `mysql_user` (owned by the monitoring capability; rename only).
- `.github/renovate.json5`: drop the `community.mysql` `allowedVersions: '<5'` rule (its comment points at this change).
- No behaviour change is intended. Check the `ansible.mysql` changelog for changed defaults before renaming, in particular `column_case_sensitive` on `mysql_user` (set explicitly in `roles/cloud`), check-mode support of `mysql_query`, and `login_unix_socket` / `login_host` defaults, which the root reconciliation in `roles/database` depends on.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None (a dependency rename; the `database`, `cloud` and `monitoring` behaviour must stay as specified).

## Impact

- `requirements.yml`, `.github/renovate.json5`, `roles/database`, `roles/cloud`, `roles/monitoring`.
- The dev container and CI install collections from `requirements.yml`; rebuild/re-sync after the change.
