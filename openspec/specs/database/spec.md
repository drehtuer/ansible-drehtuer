# database Specification

## Purpose

Provide the host's shared MariaDB and Redis instances, both reachable from this host only, with a MariaDB root account that is reconciled to one known configuration on every run so a rebuild reproduces production.

## Requirements

### Requirement: MariaDB binding is owned by the repository
The role SHALL install `mariadb-server`, `mariadb-client` and `python3-mysqldb` and SHALL set MariaDB's listen address from `database.mysql.bind_address` (loopback) through the drop-in `/etc/mysql/mariadb.conf.d/99-bind-address.cnf`. It SHALL NOT edit or replace the package-owned `50-server.cnf`, so that a package upgrade can neither expose the server nor take other packaged settings away.

#### Scenario: Package upgrade rewrites the packaged config
- **GIVEN** a converged host
- **WHEN** a MariaDB package upgrade rewrites `50-server.cnf`
- **THEN** MariaDB still listens on `database.mysql.bind_address` only, because the `conf.d` drop-in is read after the packaged file

#### Scenario: Drop-in changes
- **WHEN** the rendered `99-bind-address.cnf` changes
- **THEN** MariaDB is restarted and enabled

### Requirement: Root authenticates by socket or password
The role SHALL leave `root@localhost` `IDENTIFIED VIA unix_socket OR mysql_native_password`, with the password from `database.mysql.root.password`. The socket half guarantees the system root user, a bare `mariadb`, `/etc/mysql/debian.cnf` and the backup dump always get in; the password half is what Ansible's MySQL tasks and non-root system users authenticate with.

#### Scenario: Root over the socket
- **WHEN** the system root user runs `mariadb` without a password
- **THEN** the login succeeds

#### Scenario: Non-root user without a password
- **WHEN** a non-root system user connects as `root` without a password
- **THEN** MariaDB refuses the login (error 1698)

### Requirement: Root authentication is reconciled on every run
The role SHALL read how `root@localhost` authenticates on every run, including under check mode, by comparing the stored hash against `PASSWORD()` of the inventory value server-side and checking for the `unix_socket` alternative, and SHALL run `ALTER USER` only when either half is missing or wrong. The `/root/.mysql_root_password_set` marker SHALL NOT gate this. Tasks touching the root password SHALL be `no_log`.

#### Scenario: Converged host
- **GIVEN** root already has both methods and the inventory password
- **WHEN** the role runs
- **THEN** no change is reported

#### Scenario: Root changed by hand
- **GIVEN** someone removed the socket alternative or changed the password by hand
- **WHEN** the role or `invoke check-drift` runs
- **THEN** the drift is detected and (outside check mode) corrected

### Requirement: Reconciling tasks supply both socket and password
Every task the role runs as root SHALL connect over `database.mysql.socket` and also pass the root user and password, so that the reconciliation can reach a host whose root is password-only as well as a host with Ubuntu's socket-only default.

#### Scenario: Host with password-only root
- **GIVEN** `root@localhost` accepts only the password
- **WHEN** the role runs
- **THEN** it authenticates with the password and adds the socket alternative without changing the password

### Requirement: No password-only root on the loopback address
The role SHALL ensure no `root@<database.mysql.ip4>` account (e.g. `root@127.0.0.1`) exists. The only root account SHALL be `root@localhost`.

#### Scenario: Leftover loopback root
- **GIVEN** an account `root@127.0.0.1` exists
- **WHEN** the role runs
- **THEN** that account is dropped

### Requirement: Default MariaDB accounts are hardened
Whenever the root account is reconciled, the role SHALL remove anonymous users, drop `root@%` and `root@::1`, delete the `test` database, and create the `/root/.mysql_root_password_set` marker. Every MariaDB account SHALL be scoped to the local host.

#### Scenario: First run on a fresh host
- **WHEN** the role runs against a freshly installed MariaDB
- **THEN** no anonymous user, no remote root and no `test` database remain afterwards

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
MariaDB (3306) and Redis (6379) SHALL NOT be reachable from any other host. Exposure is layered: both bind loopback only, the firewall opens neither port, and MariaDB accounts are host-scoped, so exposing either service would take both a binding change and a firewall change.

#### Scenario: Remote connection attempt
- **WHEN** a remote host connects to port 3306 or 6379 on any public address
- **THEN** the connection does not reach the service
