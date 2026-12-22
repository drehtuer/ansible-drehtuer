## ADDED Requirements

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

## MODIFIED Requirements

### Requirement: Neither database is reachable off-host
MariaDB (3306), PostgreSQL (5432) and Redis (6379) SHALL NOT be reachable from any other host. Exposure is layered: all three bind loopback only, the firewall opens none of their ports, MariaDB accounts are host-scoped and `pg_hba.conf` admits loopback and the socket only, so exposing any of them would take both a binding change and a firewall change.

#### Scenario: Remote connection attempt
- **WHEN** a remote host connects to port 3306, 5432 or 6379 on any public address
- **THEN** the connection does not reach the service
