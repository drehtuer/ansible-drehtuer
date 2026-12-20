## ADDED Requirements

### Requirement: Old PostgreSQL server kept across the release upgrade
Before `do-release-upgrade` the role SHALL mark the running PostgreSQL major's server package as manually installed, so neither the pre-upgrade autoremove nor the release upgrade removes the binaries the existing cluster still needs.

#### Scenario: Release upgrade brings a new major
- **GIVEN** the host runs PostgreSQL 16 and the target release packages 18
- **WHEN** the release upgrade completes
- **THEN** `postgresql-16` is still installed and the `16/main` cluster can still be started

### Requirement: PostgreSQL cluster carried to the new major
After the reboot and release check, when `pg_lsclusters` shows the `main` cluster on an older major than the newest installed server, the role SHALL run `pg_upgradecluster <old> main` and fail unless the new cluster is online. It SHALL NOT drop the old cluster; the role names it so it can be dropped by hand once the services are verified.

#### Scenario: Cluster on the previous major
- **GIVEN** the upgrade left `16/main` online and `postgresql-18` installed
- **WHEN** the role continues after the reboot
- **THEN** `18/main` is online with the same databases, `16/main` is stopped and still present, and the role reports it for removal

#### Scenario: Host without PostgreSQL
- **WHEN** `pg_lsclusters` is not installed or lists no cluster
- **THEN** the step does nothing
