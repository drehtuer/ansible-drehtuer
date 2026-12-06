# pro Specification

## Purpose

Attach production to Ubuntu Pro and keep the listed Pro services enabled, so that security fixes Canonical publishes only through ESM (universe packages such as NSD, ImageMagick, OpenEXR and Tesseract) reach the host.

## Requirements

### Requirement: No-op without a token
The role SHALL do nothing when `pro_token` is empty. The role default is empty and only `inventories/group_vars/production/pro.yml` sets a (vaulted) token, so lab guests never attach and do not use up the subscription's machines.

#### Scenario: Lab guest
- **GIVEN** a `testlab` host, where `pro_token` is empty
- **WHEN** the pro role runs
- **THEN** no package is installed, nothing is attached and every task is skipped

### Requirement: Attach with only the listed services
On a host that is not attached, the role SHALL install `ubuntu-pro-client` and attach with `enable_services` set to `pro.services` (`esm-apps`, `esm-infra`), replacing the default service set so that livepatch is not enabled; kernel updates are applied by reboot through the apt role.

#### Scenario: First attach
- **GIVEN** production is not attached
- **WHEN** the pro role runs
- **THEN** the host is attached with `esm-apps` and `esm-infra` enabled
- **AND** livepatch is not enabled

### Requirement: Token never exposed
The token SHALL reach the host only through an attach config (`/root/pro-attach.yml`, mode `0600`) passed with `pro attach --attach-config`, never on a command line; the config SHALL be removed in an `always` block whether attaching succeeded or not, and the tasks touching the token SHALL be `no_log`. The token is interpolated as text, because a vaulted value dumped with `to_nice_yaml` stays encrypted and the Pro client cannot parse it.

#### Scenario: Attach fails
- **WHEN** `pro attach` fails during the role
- **THEN** `/root/pro-attach.yml` is removed anyway
- **AND** neither the log nor `--diff` output shows the token

### Requirement: Attached host only gains missing services
On a host that is already attached, the role SHALL enable only those `pro.services` entries that are not enabled yet and SHALL change nothing else; services not listed are left as they are.

#### Scenario: Service disabled by hand
- **GIVEN** production is attached and `esm-apps` was disabled by hand
- **WHEN** the pro role runs
- **THEN** `esm-apps` is enabled again and no other service changes

#### Scenario: Nothing missing
- **GIVEN** every listed service is enabled
- **WHEN** the pro role runs
- **THEN** it reports no change

### Requirement: Status read in check mode
The role SHALL read `pro status --format json` even in check mode, so a drift check knows whether the host is attached instead of assuming it is not.

#### Scenario: Drift check
- **WHEN** `invoke check-drift` runs the pro playbook against an attached host with all services enabled
- **THEN** no attach or enable is reported as pending

### Requirement: ESM fixes install unattended
The enabled ESM services SHALL be origins that unattended-upgrades already allows through the packaged `50unattended-upgrades`, so ESM fixes install unattended like every other security update without further configuration.

#### Scenario: ESM security fix published
- **GIVEN** a fix for a universe package is published only to `esm-apps`
- **WHEN** unattended-upgrades runs on production
- **THEN** the fix is installed
