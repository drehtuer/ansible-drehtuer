## MODIFIED Requirements

### Requirement: Neither database is reachable off-host
PostgreSQL (5432) and Redis (6379) SHALL NOT be reachable from any other host. Exposure is layered: both bind loopback only, the firewall opens neither port, and `pg_hba.conf` admits loopback and the socket only, so exposing either service would take both a binding change and a firewall change.

#### Scenario: Remote connection attempt
- **WHEN** a remote host connects to port 5432 or 6379 on any public address
- **THEN** the connection does not reach the service

#### Scenario: MariaDB gone
- **WHEN** the role has converged after this change
- **THEN** no `mariadb-server` package is installed and nothing listens on port 3306

## ADDED Requirements

### Requirement: Removing MariaDB keeps its data
Before purging `mariadb-server`, the role SHALL answer the package's question whether to remove the databases (`mariadb-server/postrm_remove_databases`) with no, because the purge otherwise deletes the data directory. The data directory SHALL only be deleted by hand.

#### Scenario: Host that still runs MariaDB
- **GIVEN** `mariadb-server` is installed and holds databases
- **WHEN** the role runs
- **THEN** the package is purged and `/var/lib/mariadb` (or `/var/lib/mysql` on a host upgraded from an older release) is still there

#### Scenario: Host that never had MariaDB
- **WHEN** the role runs
- **THEN** the MariaDB tasks report no change

## REMOVED Requirements

### Requirement: MariaDB binding is owned by the repository
**Reason**: MariaDB is removed. Its only users, Nextcloud and the mysqld exporter, have moved to PostgreSQL or are gone.
**Migration**: PostgreSQL's binding is owned through its drop-in ("PostgreSQL settings live in a drop-in", "PostgreSQL listens on loopback for both address families").

### Requirement: Root authenticates by socket or password
**Reason**: MariaDB is removed.
**Migration**: PostgreSQL's superuser authenticates by `peer` only ("Client authentication is owned by the repository").

### Requirement: Root authentication is reconciled on every run
**Reason**: MariaDB is removed. PostgreSQL's superuser has no password to reconcile.
**Migration**: None needed. `pg_hba.conf` is written in full on every run.

### Requirement: Reconciling tasks supply both socket and password
**Reason**: MariaDB is removed.
**Migration**: PostgreSQL tasks run as the system user `postgres` over the socket.

### Requirement: No password-only root on the loopback address
**Reason**: MariaDB is removed.
**Migration**: `pg_hba.conf` admits the superuser over the socket only.

### Requirement: Default MariaDB accounts are hardened
**Reason**: MariaDB is removed.
**Migration**: PostgreSQL accounts follow "Application accounts own only their database".
