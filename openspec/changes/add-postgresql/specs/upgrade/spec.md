## ADDED Requirements

### Requirement: Old PostgreSQL server kept across the release upgrade
Before `do-release-upgrade` the role SHALL mark the running PostgreSQL major's server package as manually installed, so neither the pre-upgrade autoremove nor the release upgrade removes the binaries the existing cluster still needs.

#### Scenario: Release upgrade brings a new major
- **GIVEN** the host runs PostgreSQL 16 and the target release packages 18
- **WHEN** the release upgrade completes
- **THEN** `postgresql-16` is still installed and the `16/main` cluster can still be started

### Requirement: Empty auto-created cluster removed first
After the reboot and release check, when the *online* `main` cluster is on an older major than the newest installed server, the role SHALL drop the `<new>/main` cluster the package install created, with `pg_dropcluster --stop <new> main`, because `pg_upgradecluster` refuses to run while it exists. It SHALL drop it only after asserting that its databases are exactly `postgres`, `template0` and `template1`, and SHALL fail without dropping anything otherwise.

#### Scenario: New cluster is not empty
- **GIVEN** `18/main` holds a database other than `postgres`, `template0` and `template1`
- **WHEN** the role reaches the cluster step
- **THEN** it fails, and both clusters are left as they are

### Requirement: PostgreSQL cluster carried to the new major
The role SHALL then run `pg_upgradecluster <old> main`, and fail unless the new cluster is online and lists the same databases as the old one, since an empty cluster is online too. It SHALL NOT drop the old cluster; the role names it so it can be dropped by hand once the services are verified.

#### Scenario: Cluster on the previous major
- **GIVEN** the upgrade left `16/main` online, and installing `postgresql-18` created an empty `18/main`
- **WHEN** the role continues after the reboot
- **THEN** the empty `18/main` is dropped, the upgraded `18/main` is online with the same databases as `16/main`, `16/main` is stopped and still present, and the role reports it for removal

#### Scenario: Re-run after a finished upgrade
- **GIVEN** `18/main` is online with the databases, and the old `16/main` is stopped and not yet dropped
- **WHEN** the role runs again
- **THEN** the cluster steps do nothing, and the old cluster is reported for removal again

#### Scenario: Host without PostgreSQL
- **WHEN** `pg_lsclusters` is not installed or lists no cluster
- **THEN** the step does nothing
