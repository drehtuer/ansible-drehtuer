# Add PostgreSQL to the database role

## Why

Two planned services need PostgreSQL: Artifact Keeper supports nothing else (PostgreSQL 16 or newer), and Forgejo should start on it rather than be migrated later. `carcosa` runs only MariaDB and Redis today. Adding PostgreSQL first, on its own, lets `add-forgejo` and `add-artifact-keeper` depend on a verified database. It also opens the way for `move-nextcloud-to-postgresql`, after which MariaDB can be removed and the host runs a single database server again.

## What Changes

- `roles/database` installs PostgreSQL from the Ubuntu archive (the release's packaged major; Artifact Keeper needs at least 16) next to MariaDB and Redis. MariaDB is not touched by this change.
- Settings the role owns go into a drop-in under `/etc/postgresql/<major>/main/conf.d/`, never into the packaged `postgresql.conf`, the same way `roles/apt` uses its own `apt.conf.d` files.
- PostgreSQL listens on loopback only (`127.0.0.1`, `::1`) and the unix socket. The firewall opens nothing for it, in line with "Neither database is reachable off-host".
- `pg_hba.conf` is owned by the role: `peer` for the `postgres` superuser on the socket, `scram-sha-256` for application accounts on loopback, and no `trust` line anywhere.
- Each consuming role creates its own database and owner account, as `roles/cloud` does for MariaDB today. That role gets all privileges on its own database and nothing beyond it. Passwords are vaulted per environment (`group_vars/production`, `group_vars/testlab`, `inventories/test`).
- `roles/backup` dumps every PostgreSQL database before the snapshot, as it does for MariaDB: `pg_dump --format=custom` per database plus `pg_dumpall --globals-only` for roles and grants. Each dump is written to a temporary name and renamed, so an interrupted dump never leaves a truncated file.
- `roles/monitoring` gains an opt-in `postgres` exporter. It connects over the socket as a dedicated role with `pg_monitor`, binds `127.0.0.1` like every other exporter, and `pg_up` joins the service alerts.
- `roles/upgrade` handles the major-version change an Ubuntu release upgrade brings. The new release installs a new PostgreSQL major beside the old one, and the cluster has to be moved with `pg_upgradecluster` before the old packages go. This is verified on `hastur`, which is kept one release behind for this purpose.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `database`: PostgreSQL joins MariaDB and Redis, with its own binding, authentication and account rules. "Neither database is reachable off-host" covers all three.
- `backup`: "Every database is dumped" and "Dumps before the snapshot" cover PostgreSQL as well as MariaDB.
- `monitoring`: a PostgreSQL exporter and a `pg_up` service alert.
- `upgrade`: a release upgrade carries the PostgreSQL cluster to the new major.

## Impact

- `roles/database` (tasks, templates, defaults, `meta/argument_specs.yml`, molecule scenario), `roles/backup` (dump script and its tests), `roles/monitoring` (exporter, scrape job, rules), `roles/upgrade`.
- `requirements.yml`: the `community.postgresql` collection, pinned like the others and kept current by Renovate.
- Inventories: new vaulted account passwords; every copy of a role's inventory dict needs the new keys.
- Verified on `yuggoth` first, then `carcosa`. No maintenance window is needed, since nothing existing switches over. The release-upgrade path is verified on `hastur`.
- Ordering: this change comes before `add-forgejo`, `add-artifact-keeper` and `move-nextcloud-to-postgresql`.
- Traps:
  - `apt` unattended autoremove must not remove the old major's binaries before `pg_upgradecluster` has run. Check this on `hastur` before relying on the upgrade path.
  - A dump made under a different `pg_dump` major than the server's can be refused on restore. The backup role uses the server's own client binaries.
