# upgrade Specification

## Purpose

Perform an Ubuntu release upgrade (for example 24.04 to 26.04) unattended and only on explicit request, preparing the host so `do-release-upgrade` can complete and verifying the target release afterwards.

## Requirements

### Requirement: Explicit opt-in only
`playbooks/upgrade.yml` SHALL be tagged `never` and `release-upgrade` and nothing else, and SHALL NOT be imported by `playbooks/site.yml` or any other playbook, so the upgrade runs only with `--tags release-upgrade` (`invoke run-playbook --playbook=playbooks/upgrade.yml --tags=release-upgrade --hosts=<host>`).

#### Scenario: Untagged run
- **WHEN** `playbooks/upgrade.yml` runs without `--tags release-upgrade`, or with `--tags all` or `--tags upgrade`
- **THEN** no upgrade task runs

### Requirement: Target release required
The role SHALL fail unless the host is Ubuntu and `upgrade.target_release` is set; the default is empty, and a host opts in by setting it in `inventories/host_vars/<host>/upgrade.yml`.

#### Scenario: No target set
- **GIVEN** `upgrade.target_release` is empty
- **WHEN** the role runs with the opt-in tag
- **THEN** it fails with a message naming the variable, before changing anything

### Requirement: No-op once the target is reached
The role SHALL compare the running release against `upgrade.target_release` and do nothing when the host is already at or above it, so the setting can stay in the inventory after the upgrade.

#### Scenario: Already upgraded
- **GIVEN** the host runs 26.04 and the target is `26.04`
- **WHEN** the role runs
- **THEN** it reports nothing to do and changes nothing

### Requirement: Current release fully upgraded first
Before switching release the role SHALL refresh the apt cache, run a full upgrade with autoremove, and reboot when `/var/run/reboot-required` exists, because `do-release-upgrade` refuses to start while a reboot is pending.

#### Scenario: Kernel installed by the pre-upgrade
- **GIVEN** the full upgrade installed a new kernel
- **WHEN** the role continues
- **THEN** the host reboots before `do-release-upgrade` is started

### Requirement: Services with release-specific configuration stopped and disabled
Before the release upgrade the role SHALL stop and disable every service in `upgrade.services_stopped` (Dovecot for 26.04), because a package postinst restarts an enabled service and aborts the upgrade if the old configuration fails on the new version. The role SHALL NOT start them again; their own playbooks do, once they have written the new release's configuration, and the role names them at the end.

#### Scenario: Dovecot across 24.04 to 26.04
- **GIVEN** `upgrade.services_stopped` lists `dovecot`
- **WHEN** the release upgrade installs Dovecot 2.4
- **THEN** the postinst does not start Dovecot and the upgrade completes
- **AND** the role reports Dovecot as still stopped so its playbook can be run

### Requirement: Release resolved by Ubuntu's tooling
The role SHALL install `ubuntu-release-upgrader-core`, set `Prompt=` in `/etc/update-manager/release-upgrades` to `upgrade.prompt` (`lts`), and run `do-release-upgrade -f DistUpgradeViewNonInteractive -m server` non-interactively, letting the tool resolve the release to move to rather than passing it literally.

#### Scenario: LTS to LTS
- **GIVEN** the prompt is `lts`
- **WHEN** `do-release-upgrade` runs
- **THEN** it upgrades to the next LTS release, skipping interim releases

### Requirement: Survives a long run and network interruption
`do-release-upgrade` SHALL run asynchronously with polling (`upgrade.async_timeout`, default 5400 s; `upgrade.poll_interval`, 30 s), so it does not depend on one unbroken SSH connection.

#### Scenario: Network blip during the upgrade
- **WHEN** networking is briefly interrupted while the upgrade runs
- **THEN** the task keeps polling and completes when the upgrade finishes

### Requirement: Stable Python interpreter
`playbooks/upgrade.yml` SHALL set `ansible_python_interpreter` to `/usr/bin/python3`, because the discovered versioned interpreter (for example `/usr/bin/python3.12`) is removed by the upgrade and every later task, including polling the async job, would fail.

#### Scenario: Python version changes
- **WHEN** the release upgrade replaces Python 3.12
- **THEN** polling and the remaining tasks keep working through `/usr/bin/python3`

### Requirement: Reboot and verify
After `do-release-upgrade` the role SHALL reboot (waiting up to `upgrade.reboot_timeout`), re-gather facts, and fail unless the running release is at least `upgrade.target_release`.

#### Scenario: Upgrade did not take
- **WHEN** the host comes back from the reboot still on the old release
- **THEN** the role fails naming the release it found and the one expected

### Requirement: Old PostgreSQL server kept across the release upgrade
Before `do-release-upgrade` the role SHALL mark the running PostgreSQL major's server package as manually installed, so neither the pre-upgrade autoremove nor the release upgrade removes the binaries the existing cluster still needs.

#### Scenario: Release upgrade brings a new major
- **GIVEN** the host runs PostgreSQL 16 and the target release packages 18
- **WHEN** the release upgrade completes
- **THEN** `postgresql-16` is still installed and the `16/main` cluster can still be started

### Requirement: Empty auto-created cluster removed first
In the release-upgrade run, after the reboot and release check, when the online `main` cluster is on an older major than the newest installed server, the role SHALL drop the empty `<new>/main` the package install created (`pg_dropcluster --stop <new> main`), since `pg_upgradecluster` refuses to run while it exists. It SHALL drop it only after asserting that its databases are exactly `postgres`, `template0` and `template1`, and SHALL fail without dropping anything otherwise.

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

#### Scenario: Host without PostgreSQL
- **WHEN** `pg_lsclusters` is not installed or lists no cluster
- **THEN** the step does nothing
