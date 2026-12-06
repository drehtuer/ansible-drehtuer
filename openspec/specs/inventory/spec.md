# inventory Specification

## Purpose

Defines the shape and placement of inventory data: the host groups, one top-level dict per role validated by its argument spec, where a variable file belongs, and the fake inventory the tests run against.

## Requirements

### Requirement: Host groups
`inventories/machines.yml` SHALL hold two top-level groups: `production` (the served host, `carcosa`) and `testlab`, which has the children `testlab_vm` (`yuggoth`, `hastur`) and `testlab_metal` (`nyarlathotep`). Each host SHALL define `hostname`, `hostname_fqdn`, `ip_v4` and `ip_v6`; production defines `domain` and `domain_aliases` on the host.

#### Scenario: Selecting the lab
- **WHEN** a run is narrowed to `testlab`
- **THEN** it covers every lab host and no production host

### Requirement: One top-level dict per role
Every role's inventory input SHALL be a single top-level dict named after the role (for example `mail:`, `database:`), not flat `<role>_<setting>` variables. The `var-naming[no-role-prefix]` rule SHALL be suppressed only at that top-level key in each role's `defaults/main.yml`; any other unprefixed variable a role introduces (a `register:`, a `set_fact:`) SHALL carry the role prefix.

#### Scenario: Registering a result
- **WHEN** a role registers a command result
- **THEN** the variable name starts with the role name, as `http_openssl_kems` does

### Requirement: Argument specs validate every input
Each role that takes inventory input SHALL declare it in `meta/argument_specs.yml`, so a missing or misshapen variable fails at the start of the role with a named error instead of part-way through a run. `dns` and `upgrade` currently have no argument spec; `cron` takes no input.

#### Scenario: Missing key
- **WHEN** a required key of a role's dict is absent from the inventory and the defaults
- **THEN** the role fails before its first task with an error naming the key

### Requirement: Overrides replace, they do not merge
Overriding a role's top-level dict in the inventory SHALL replace the role default entirely, so an override SHALL repeat every key the role needs.

#### Scenario: Partial override
- **WHEN** `group_vars` overrides `cloud:` with only the keys it wants to change
- **THEN** the keys left out are undefined for the role, and its argument spec validation fails on any of them that is required

### Requirement: group_vars versus host_vars
A variable file SHALL go in `host_vars/<host>/` when its content is about that host's identity — connection details (`connection.yml`), the accounts on it (`users.yml`), the domains and certificate it serves (`http.yml`), the mailboxes it hosts (`mail.yml`), its zones (`nsd.yml`). It SHALL go in `group_vars/` when it configures a service that would be identical on another host, such as package lists, firewall policy, tuning, or a cross-role constant like `spam.milter_port`.

#### Scenario: Adding a service setting
- **WHEN** a new database tuning value is added
- **THEN** it goes into a `group_vars` file, not into `host_vars/carcosa/`

### Requirement: Environment-specific values per group
Anything that differs between production and the lab, credentials above all, SHALL live in `group_vars/production/` or `group_vars/testlab/`, never in `group_vars/all/`.

#### Scenario: A new service password
- **WHEN** a role gains a password
- **THEN** a production value is vaulted in `group_vars/production/` and a separate lab value in `group_vars/testlab/`

### Requirement: The lab group shares one identity
Every test host SHALL be configured identically except for its connection details: the lab's `users.yml`, `http.yml`, `mail.yml` and `identity.yml` (domain `lab.lan`, alias `lab.test`) SHALL sit in `group_vars/testlab/` rather than per host, so adding a test host costs one entry in `machines.yml` and one `connection.yml`.

#### Scenario: Adding a third lab guest
- **WHEN** a new guest is added to `testlab_vm`
- **THEN** only its `machines.yml` entry and `host_vars/<host>/connection.yml` are new

### Requirement: Fake inventory for tests
`inventories/test/` SHALL be a complete, fake and unencrypted inventory, with one `group_vars/all/<role>.yml` per role that takes input, used only by the static tests. Nothing SHALL be deployed from it, and every pin it repeats SHALL move with the real one.

#### Scenario: A version pin moves
- **WHEN** Renovate bumps a pinned version in a role default
- **THEN** the same pull request moves the copy in `inventories/test/`
