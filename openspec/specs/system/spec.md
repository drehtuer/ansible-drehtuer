# system Specification

## Purpose

Give the host its identity and base settings: hostname, the local resolution table in `/etc/hosts`, the generated locales, and the kernel modules that must never load.

## Requirements

### Requirement: Hostname
The role SHALL set the system hostname to `hostname_fqdn` from the inventory.

#### Scenario: Hostname applied
- **WHEN** the system role runs on a host whose inventory sets `hostname_fqdn`
- **THEN** the host's hostname is that fully qualified name

### Requirement: Hosts file is owned by the role
The role SHALL render `/etc/hosts` in full, replacing whatever the install image left there, so that no stale image name (such as the Hetzner base image name mapped to the public addresses) survives a rename and local reverse lookups agree with public DNS.

#### Scenario: Image name removed
- **GIVEN** `/etc/hosts` maps the public addresses to the install image's name
- **WHEN** the system role runs
- **THEN** `/etc/hosts` maps those addresses to the host's own names only
- **AND** `getent hosts <public address>` returns the host's FQDN

### Requirement: Only addresses the host holds are written
The role SHALL write a line for `ip_v4` or `ip_v6` only when that address appears in the gathered facts (`all_ipv4_addresses` / `all_ipv6_addresses`), so that a host is never named by an address it cannot reach. `playbooks/system.yml` therefore gathers facts.

#### Scenario: Declared IPv6 the host does not have
- **GIVEN** a lab guest whose inventory declares an `ip_v6` it does not hold
- **WHEN** the system role runs
- **THEN** `/etc/hosts` has no line for that IPv6 address
- **AND** the IPv4 line is written if the guest holds `ip_v4`

### Requirement: FQDN first on each host line
Each host line in `/etc/hosts` SHALL list `hostname_fqdn` first, then the short `hostname`, then any `system.extra_names`, because `hostname -f` and most software take the first name after the address as the FQDN.

#### Scenario: Line order
- **WHEN** `/etc/hosts` is rendered for a host holding `ip_v4`
- **THEN** the line reads `<ip_v4> <hostname_fqdn> <hostname>` followed by the extra names, in that order

### Requirement: Extra names for served names DNS does not know
The role SHALL add every entry of `system.extra_names` to the host's own address lines. It is empty on a host whose served names resolve in public DNS; on the lab it lists every served name, derived from the same `domain`, `domain_aliases` and `http.letsencrypt.subdomains` that `http.domains` uses, so the host can reach its own vhosts (Nextcloud's `notify_push` setup fetches its own `cloud.<domain>`).

#### Scenario: Lab guest resolves its own vhost
- **GIVEN** a lab guest whose domains resolve nowhere and whose `system.extra_names` lists the served names
- **WHEN** a process on the guest resolves `cloud.<domain>`
- **THEN** the name resolves to the guest's own address from `/etc/hosts`

#### Scenario: Production keeps the list empty
- **WHEN** the system role runs on `carcosa`
- **THEN** its host lines carry only the FQDN and the short name

### Requirement: Locales
The role SHALL generate every locale in `system.locales.locale_gen`, only when it is not built yet, and on a change set the default locale to `system.locales.locale` (`LANG`) and `LC_TIME` to `system.locales.locale_time`.

#### Scenario: Missing locale generated
- **GIVEN** `en_GB.UTF-8` is listed and not yet generated
- **WHEN** the system role runs
- **THEN** the locale is generated and `LANG`/`LC_TIME` are set from the inventory

#### Scenario: Locales already present
- **GIVEN** every listed locale is already generated
- **WHEN** the system role runs again
- **THEN** no locale is regenerated and the run reports no change

### Requirement: Disabled kernel modules cannot load
For every module in `system.kernel_modules_disabled` the role SHALL write both a `blacklist <module>` and an `install <module> /bin/false` line to `/etc/modprobe.d/disabled-modules.conf`, so that neither alias loading, on-demand autoloading from a `socket()` call, nor an explicit `modprobe` can load it.

#### Scenario: Explicit load refused
- **GIVEN** `sctp` is listed in `system.kernel_modules_disabled`
- **WHEN** `modprobe -n -v sctp` is run on the host
- **THEN** it prints `install /bin/false`

#### Scenario: Already loaded module
- **GIVEN** a listed module is already loaded when the role runs
- **WHEN** the role writes the file
- **THEN** the module stays loaded until it is removed or the host reboots, and every later load attempt fails

### Requirement: SCTP is blocked by default
The role default, the lab and the test inventory SHALL list `sctp` in `system.kernel_modules_disabled`. Nothing on these hosts speaks SCTP, and the kernel's SCTP code holds the root step of the nginx2root chain; an unused protocol stays blocked unless something on the host comes to need it.

#### Scenario: Default list
- **WHEN** the system role runs with the role default or any inventory in the repository
- **THEN** `sctp` is among the disabled kernel modules
