# Design

## Context

`roles/database` installs MariaDB and Redis, both on loopback, and owns their configuration through a drop-in (MariaDB) or a full file (Redis). `roles/backup` dumps every MariaDB database with `mariadb-dump`, using a root credential in a `--defaults-extra-file`, before the restic snapshot. `roles/monitoring` runs packaged exporters on `127.0.0.1`. The mysqld exporter authenticates through the unix socket, so no password exists for it. `roles/upgrade` performs Ubuntu release upgrades only under `--tags release-upgrade`. `hastur` is kept one release behind so that path can be exercised for real.

See `proposal.md` for why PostgreSQL is added now.

## Goals / Non-Goals

**Goals:**
- One PostgreSQL cluster on loopback, configured the way MariaDB and Redis already are: repository-owned, drop-in where the package owns the main file.
- Backups and monitoring of it, without storing a new credential where the socket can authenticate.
- A release upgrade that moves the cluster to the new major, rather than leaving it on removed binaries.

**Non-Goals:**
- Moving Nextcloud or removing MariaDB (`move-nextcloud-to-postgresql`).
- Creating the Forgejo and Artifact Keeper databases. Each consuming role creates its own, following the account rule in the `database` spec delta.
- Replication, connection pooling, or a newer major than the archive's.

## Decisions

### Packaged major from the archive, not the PGDG repository

Use Ubuntu's `postgresql` metapackage. It is patched by unattended-upgrades and ESM like everything else on the host.

The alternative, apt.postgresql.org, offers newer majors but adds a third-party repository and key, and it couples the host's database major to an upstream schedule rather than to the release upgrade. The role fails if the archive's major is below 16, the minimum for Artifact Keeper.

### Drop-in for settings, full file for `pg_hba.conf`

Debian's `postgresql.conf` ends with `include_dir = 'conf.d'`, so `99-ansible.conf` there overrides it, as `99-bind-address.cnf` does for MariaDB.

`pg_hba.conf` has no include mechanism that keeps the packaged rules out. It is created by `pg_createcluster`, not shipped as a conffile, so owning it in full is safe across package upgrades, as `redis.conf` is.

The rules are:
- `local all all peer` (the system user `postgres`, the exporter, and the backup);
- `host all all 127.0.0.1/32 scram-sha-256` and the same for `::1/128` (application accounts);
- nothing else.

There is no `trust` line and no non-loopback line. Alternatives considered:
- `md5`: weaker, and deprecated upstream.
- Certificate authentication: no client outside the host needs it.

### Socket and peer wherever a local system user is the client

- The backup dumps as the system user `postgres`, so it stores no credential. This is unlike MariaDB, which needs `backup.mysql.defaults_file`.
- The exporter connects as the system user `prometheus` with a `pg_monitor`-only role.
- Application accounts (Forgejo, Artifact Keeper, later Nextcloud) connect over TCP on loopback with vaulted passwords, because they run as their own system users and their software expects a host and a password.

### Dump format

- One `pg_dump --format=custom` file per database. It is compressed, restorable per table with `pg_restore`, and independent of the server's major on restore, as long as the restoring `pg_restore` is at least as new.
- One `pg_dumpall --globals-only` file for roles and their password hashes. It sits in the `0700` dump directory, root-owned like the MariaDB dumps (which include the `mysql` grants).
- The dump directory is `/var/backups/postgresql` (`backup.postgresql.dump_dir`), added to `backup.paths` next to `/var/backups/mysql`.

`pg_dumpall` of everything was the alternative. It is a single plain-SQL file, so a single database can't be restored from it without editing the file.

### Account creation through `community.postgresql`

`requirements.yml` gains `community.postgresql`, pinned and watched by Renovate like `community.mysql`. Consuming roles use `postgresql_db`, `postgresql_user` and `postgresql_privs` as `become_user: postgres` over the socket, so no superuser password exists anywhere. The PostgreSQL superuser has no password at all.

### Release upgrade: keep the old binaries, then `pg_upgradecluster`

When `do-release-upgrade` installs the next release's `postgresql` metapackage, it pulls in the new major. The running cluster still needs the old major's binaries.

The role marks `postgresql-<running major>` as manually installed (`apt-mark manual`) before the pre-upgrade autoremove and the release upgrade. After the reboot and the release check, it moves the cluster:

1. Installing `postgresql-<new>` for the first time makes `postgresql-common` create an empty `<new>/main` (`create_main_cluster` defaults to true). `pg_upgradecluster` stops with "target cluster <new>/main already exists" while it is there. The role lists that cluster's databases, asserts they are only `postgres`, `template0` and `template1`, and then runs `pg_dropcluster --stop <new> main`. Anything else fails the role before a drop.
2. It runs `pg_upgradecluster <old> main`, using the default dump-and-restore method, which is fine at this size and safe with a different major.
3. It fails unless the new cluster is online *and* lists the same databases as the old one. Being online alone proves nothing, since the empty auto-created cluster was online too.

The step runs only in the run that performs the release upgrade, inside the block of `roles/upgrade` that is skipped once the target release is reached, so "No-op once the target is reached" stays as it is. A re-run does not retry it. If `pg_upgradecluster` fails, that run fails loudly, the old cluster stays online and serving, and the cluster is moved by hand with the same three steps, written down in `doc/` (task 6). The trigger is the *online* `main` cluster being on an older major, so a cluster that was already moved by hand is left alone.

*Alternative:* set `create_main_cluster = false` in `/etc/postgresql-common/createcluster.conf` before `do-release-upgrade`, so the empty cluster is never created. Rejected: it depends on a conffile edit surviving the release upgrade's conffile prompts, and it would silently change what a fresh install does too. Dropping an asserted-empty cluster works whatever the package did.

The old cluster is kept, stopped, and named in the role's final message. It is dropped by hand (`pg_dropcluster <old> main`) once the consuming services are verified.

Services that use PostgreSQL go into `upgrade.services_stopped`, so nothing writes during the cluster upgrade. Each change that adds a PostgreSQL client owns its entry: `add-forgejo` adds `forgejo`, `add-artifact-keeper` adds `artifact-keeper`, and `move-nextcloud-to-postgresql` adds `notify_push` and the running release's PHP-FPM unit. The list is inventory data; the `upgrade` requirement that uses it does not change. Their own playbooks start them again, as with Dovecot today.

## Risks / Trade-offs

- **[Risk]** `do-release-upgrade` removes obsolete packages as part of the upgrade, and `apt-mark manual` may not protect a package that has no candidate in the new release. → This is the reason the release path is verified on `hastur` before `carcosa` relies on it. If the mark is not enough, the fallback is to run `pg_dumpall` before the release upgrade and restore it into the new cluster.
- **[Risk]** A second database server is more to patch and back up until MariaDB is gone. → It comes from the archive (patched by unattended-upgrades) and `move-nextcloud-to-postgresql` removes MariaDB afterwards.
- **[Trade-off]** The archive's major lags upstream. → Artifact Keeper needs 16 and the role checks it. A newer major arrives with each release upgrade.
- **[Risk]** Dumps of a large database are slower than MariaDB's `--single-transaction` dump. → Nextcloud is not on PostgreSQL yet. Measure the dump time in `move-nextcloud-to-postgresql`, before the maintenance-mode window in the backup grows.

## Migration Plan

1. Merge the role changes, and run `invoke lint` and `invoke test-static`.
2. Deploy `playbooks/database.yml`, `playbooks/backup.yml` and `playbooks/monitoring.yml` to `yuggoth`. Check the cluster, the listeners, `pg_hba.conf`, a dump in `/var/backups/postgresql`, and `pg_up`.
3. On `hastur`, install PostgreSQL with the database playbook, run `playbooks/upgrade.yml --tags release-upgrade`, and confirm the cluster arrives on the new major with a test database intact.
4. Deploy the same three playbooks to `carcosa`. Nothing existing switches over, so no maintenance window is needed.

Rollback before any consumer exists: purge `postgresql*` and remove the drop-in, the dump path and the exporter. Nothing depends on PostgreSQL until `add-forgejo` or `add-artifact-keeper` lands.

## Open Questions

- PostgreSQL memory settings (`shared_buffers`, `work_mem`) for a host that also runs MariaDB, Nextcloud and the runners. The packaged defaults are small and safe; tune them only if the exporter shows pressure.
