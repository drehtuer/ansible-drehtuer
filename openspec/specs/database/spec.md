# database Specification

## Purpose

Provide the host's shared PostgreSQL and Redis instances, all reachable from this host only. PostgreSQL authenticates by peer on its socket and by SCRAM on loopback, and each service gets its own database and account.

## Requirements

### Requirement: Redis configuration is complete in itself
The role SHALL install `redis-server` and `redis-tools` and SHALL write `/etc/redis/redis.conf` in full, replacing the packaged file. Because nothing from the packaged file survives, the template SHALL set `supervised systemd` and `dir /var/lib/redis` explicitly: without `dir`, RDB snapshots fail and Redis answers every write with `MISCONF` while `PING` still looks healthy, silently breaking RSpamd's Bayes learning and Nextcloud's file locking.

#### Scenario: Writes succeed
- **WHEN** a client writes a key on a converged host
- **THEN** Redis answers `OK` rather than `MISCONF`, and `CONFIG GET dir` returns `/var/lib/redis`

#### Scenario: Config changes
- **WHEN** the rendered `redis.conf` changes
- **THEN** `redis-server` is restarted and enabled

### Requirement: Redis listens on loopback for both address families
Redis SHALL bind `database.redis.ip4` and `database.redis.ip6` (`127.0.0.1` and `::1`) on `database.redis.port` (6379) and offer `database.redis.databases` (16) logical databases. It SHALL run without a password and with protected mode left at Redis' default (on), relying on the loopback binding.

#### Scenario: Local client over IPv6
- **WHEN** a local client connects to `[::1]:6379`
- **THEN** the connection is accepted

### Requirement: Neither database is reachable off-host
PostgreSQL (5432) and Redis (6379) SHALL NOT be reachable from any other host. Exposure is layered: both bind loopback only, the firewall opens neither port, and `pg_hba.conf` admits loopback and the socket only, so exposing either service would take both a binding change and a firewall change.

#### Scenario: Remote connection attempt
- **WHEN** a remote host connects to port 5432 or 6379 on any public address
- **THEN** the connection does not reach the service

#### Scenario: MariaDB gone
- **WHEN** the role has converged
- **THEN** no `mariadb-server` package is installed and nothing listens on port 3306

### Requirement: PostgreSQL from the Ubuntu archive
The role SHALL install `postgresql` (the release's packaged major) and `python3-psycopg2` from the Ubuntu archive and use the packaged `main` cluster. It SHALL fail before configuring anything when the packaged major is older than 16, the oldest Artifact Keeper supports.

#### Scenario: Fresh host
- **WHEN** the role runs on a host without PostgreSQL
- **THEN** the packaged server is installed, the `main` cluster is online, and `pg_lsclusters` lists exactly one cluster

#### Scenario: Major too old
- **GIVEN** the archive's PostgreSQL major is 15
- **WHEN** the role runs
- **THEN** it fails naming the major it found and the minimum, before writing any PostgreSQL file

### Requirement: PostgreSQL settings live in a drop-in
Settings the role owns SHALL be written to `/etc/postgresql/<major>/main/conf.d/99-ansible.conf`, never into the packaged `postgresql.conf`, which keeps the package's `include_dir = 'conf.d'`. A change to the drop-in SHALL restart PostgreSQL.

#### Scenario: Package upgrade rewrites the packaged config
- **GIVEN** a converged host
- **WHEN** a PostgreSQL package upgrade replaces `postgresql.conf`
- **THEN** the role's settings still apply, because the `conf.d` drop-in is read after the packaged file

#### Scenario: Drop-in changes
- **WHEN** the rendered `99-ansible.conf` changes
- **THEN** PostgreSQL is restarted and enabled

### Requirement: PostgreSQL listens on loopback for both address families
PostgreSQL SHALL listen on `database.postgresql.listen_addresses` (`127.0.0.1` and `::1`) at `database.postgresql.port` (5432) and on its unix socket in `/var/run/postgresql`, and SHALL store new passwords as `scram-sha-256`.

#### Scenario: Listeners after a deploy
- **WHEN** the role has converged
- **THEN** `ss -ltn` shows port 5432 bound to `127.0.0.1` and `::1` and to no other address

### Requirement: Client authentication is owned by the repository
The role SHALL write `pg_hba.conf` in full: `peer` for unix-socket connections, `scram-sha-256` for TCP connections from `127.0.0.1/32` and `::1/128`, and nothing else. It SHALL contain no `trust` line and no line for any other address. A change SHALL reload PostgreSQL.

#### Scenario: System user over the socket
- **WHEN** the system user `postgres` runs `psql` without a password
- **THEN** the login succeeds through `peer`

#### Scenario: Application account without a password
- **WHEN** a client connects over `127.0.0.1` as an application account without a password
- **THEN** PostgreSQL refuses the login

### Requirement: Application accounts own only their database
Each consuming role SHALL create its own database and an owner account that can log in with a vaulted password and has no `SUPERUSER`, `CREATEDB`, `CREATEROLE` or `REPLICATION`. `CONNECT` on each database SHALL be revoked from `PUBLIC`, so an account can reach its own database and no other.

#### Scenario: Account reaches another database
- **GIVEN** two consuming roles each created a database and account
- **WHEN** one account connects to the other's database
- **THEN** PostgreSQL refuses the connection

### Requirement: Removing MariaDB keeps its data
Before purging `mariadb-server`, the role SHALL answer the package's question whether to remove the databases (`mariadb-server/postrm_remove_databases`) with no, because the purge otherwise deletes the data directory. The data directory SHALL only be deleted by hand.

#### Scenario: Host that still runs MariaDB
- **GIVEN** `mariadb-server` is installed and holds databases
- **WHEN** the role runs
- **THEN** the package is purged and `/var/lib/mariadb` (or `/var/lib/mysql` on a host upgraded from an older release) is still there

#### Scenario: Host that never had MariaDB
- **WHEN** the role runs
- **THEN** the MariaDB tasks report no change
