# apt Specification

## Purpose

Keep the package cache fresh, install the base package set every host carries, and configure unattended-upgrades so security and stable updates install and take effect without an operator.

## Requirements

### Requirement: Cache refresh
The role SHALL refresh the apt cache when it is older than one hour (`cache_valid_time: 3600`) before installing anything.

#### Scenario: Stale cache
- **GIVEN** the apt cache was last refreshed more than an hour ago
- **WHEN** the apt role runs
- **THEN** the cache is refreshed before the base packages are installed

### Requirement: Base package set
The role SHALL install every package in `apt.packages` without recommends.

#### Scenario: Base packages present
- **WHEN** the apt role runs
- **THEN** every package in `apt.packages` is installed

### Requirement: Full upgrade only on request
A full package upgrade (with autoremove and autoclean) SHALL run only when the `package-upgrade` tag is passed explicitly; it SHALL NOT run as a side effect of an untagged run or `--tags all`. Routine patching is left to unattended-upgrades.

#### Scenario: Untagged run
- **WHEN** `playbooks/apt.yml` runs without `--tags package-upgrade`
- **THEN** no full upgrade is performed

#### Scenario: Explicit upgrade
- **WHEN** `playbooks/apt.yml` runs with `--tags package-upgrade`
- **THEN** all packages are fully upgraded and unused packages removed

### Requirement: Unattended-upgrades configured through drop-ins
The role SHALL configure unattended-upgrades only through its own files in `/etc/apt/apt.conf.d/` — `20auto-upgrades`, `51-unattended-origins` and `52-unattended-reboot` — and SHALL NOT edit the packaged `50unattended-upgrades`, which keeps receiving package updates.

#### Scenario: Packaged file untouched
- **WHEN** the apt role runs
- **THEN** `50unattended-upgrades` is left as the package ships it
- **AND** the three drop-ins are present

### Requirement: Periodic upgrades enabled explicitly
`20auto-upgrades` SHALL enable daily package-list updates, daily unattended upgrades and a weekly autoclean, so automatic updating does not depend on a package default.

#### Scenario: Periodic settings
- **WHEN** the apt role has run
- **THEN** `APT::Periodic::Update-Package-Lists` and `APT::Periodic::Unattended-Upgrade` are `1` and `AutocleanInterval` is `7`

### Requirement: The -updates pocket is an allowed origin
When `apt.unattended.updates` is true (the default and the inventory value), `51-unattended-origins` SHALL add `${distro_id}:${distro_codename}-updates` to the allowed origins, in addition to the packaged origins (apt.conf lists accumulate, so release, `-security` and ESM stay allowed). Ubuntu does not always publish a security fix to `-security`; a kernel fix that lands only in `-updates` must still install.

#### Scenario: Kernel fix only in -updates
- **GIVEN** a fixed kernel is published to `<codename>-updates` but not to `<codename>-security`
- **WHEN** unattended-upgrades runs
- **THEN** the fixed kernel is installed

#### Scenario: Disabled
- **GIVEN** `apt.unattended.updates` is false
- **WHEN** the apt role runs
- **THEN** `51-unattended-origins` adds no origin and only the packaged origins apply

### Requirement: Automatic reboot
`52-unattended-reboot` SHALL enable an automatic reboot when an update requires one (`apt.unattended.reboot`), also with users logged in (`apt.unattended.reboot_with_users`), at `apt.unattended.reboot_time` (04:00), and SHALL remove unused kernel packages and dependencies, so that an installed kernel or libc fix actually runs.

#### Scenario: Kernel update installed overnight
- **GIVEN** unattended-upgrades installed a package that requires a reboot
- **WHEN** the configured reboot time is reached
- **THEN** the host reboots, even if an SSH session is open

### Requirement: Packages with conffile prompts are held
The configuration SHALL NOT force conffile answers; a package update that would raise a conffile prompt is held back by unattended-upgrades and needs a manual run.

#### Scenario: Conffile prompt
- **GIVEN** an update would ask about a locally modified conffile
- **WHEN** unattended-upgrades runs
- **THEN** that package is not upgraded and remains for a manual run
