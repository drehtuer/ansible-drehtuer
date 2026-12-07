# time Specification

## Purpose

Keep the clock correct with `ntpsec` against the configured upstream servers, set the timezone, and keep the hardware clock in UTC.

## Requirements

### Requirement: ntpsec against the configured servers
The role SHALL install `ntpsec` and write `/etc/ntpsec/ntp.conf` with one `server <name> iburst` line per entry in `time.ntp.server` (Hetzner's `ntp1`-`ntp3.hetzner.de` in the inventory), restarting `ntpsec` when it changes.

#### Scenario: Server list changed
- **WHEN** `time.ntp.server` changes and the role runs
- **THEN** `/etc/ntpsec/ntp.conf` lists exactly the new servers and `ntpsec` is restarted

### Requirement: Restrictive access defaults
The NTP configuration SHALL refuse modification and queries from everyone by default for IPv4 and IPv6 (`restrict default kod nomodify noquery limited`) while still accepting replies to the host's own queries, SHALL allow full access from `127.0.0.1` and `::1`, and SHALL NOT use per-server `restrict` lines, which would pin a pool name to one resolved address.

#### Scenario: Remote query
- **WHEN** a remote host sends an NTP mode 6 query to the server
- **THEN** it receives no answer

#### Scenario: Pool name rotates
- **GIVEN** an upstream name resolves to a different address than at startup
- **WHEN** ntpd synchronises
- **THEN** replies from the new address are accepted

### Requirement: No obsolete directives
The configuration SHALL NOT use `nopeer`, which ntpsec ignores with a warning at every start.

#### Scenario: Clean start
- **WHEN** `ntpsec` starts with the rendered configuration
- **THEN** it logs no `restrict nopeer ignored` warning

### Requirement: Statistics directory exists
The role SHALL create `/var/log/ntpsec` owned by `ntpsec:ntpsec`, since the package compiles it in as the statistics directory but never creates it.

#### Scenario: Fresh install
- **WHEN** the role has run on a fresh host
- **THEN** ntpd does not warn that `/var/log/ntpsec` is missing

### Requirement: Single configuration location
The role SHALL remove a stale `/etc/ntp.conf`, which ntpsec does not read.

#### Scenario: Old file present
- **GIVEN** `/etc/ntp.conf` exists from an earlier configuration
- **WHEN** the role runs
- **THEN** the file is removed

### Requirement: Timezone and UTC hardware clock
The role SHALL set the timezone to `time.timezone` (`Europe/Berlin`) with the hardware clock in UTC, write the system time to the hardware clock after a change to the packages, the NTP configuration or the timezone, and restart `cron` after a timezone change so scheduled jobs use the new zone.

#### Scenario: Timezone changed
- **WHEN** `time.timezone` changes and the role runs
- **THEN** the system timezone is updated, the hardware clock stays in UTC and is set from the system clock, and `cron` is restarted
