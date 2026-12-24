# dns Specification

## Purpose

The host's own name resolution: a local, validating, caching unbound recursor behind systemd-resolved, optionally also serving WireGuard peers through the tunnel, and never reachable as an open resolver.

## Requirements

### Requirement: Loopback-only validating recursor
The role SHALL install `unbound`, `unbound-anchor`, `dns-root-data` and `bind9-dnsutils` and configure unbound to answer on `127.0.0.1` and `::1`, allowing those sources and refusing `0.0.0.0/0` and `::0/0`. unbound SHALL NOT bind the host's public addresses, which belong to NSD.

#### Scenario: Query from outside
- **WHEN** an off-host client sends a recursive query to the host's public address
- **THEN** unbound does not answer it, and NSD answers `REFUSED` for any name outside its zones

#### Scenario: Query from the host itself
- **WHEN** a process on the host queries `127.0.0.1`
- **THEN** unbound resolves the name recursively

### Requirement: Tunnel addresses when acting as the VPN gateway
When `dns.vpn.enabled` is true, unbound SHALL additionally bind `dns.vpn.server.ip4`/`ip6` with `ip-freebind` (it starts before `wg0` exists) and allow exactly `dns.vpn.network.ip4`/`ip6`. When false, the rendered configuration SHALL contain no tunnel address.

#### Scenario: Boot before the tunnel is up
- **GIVEN** `dns.vpn.enabled` is true
- **WHEN** unbound starts before `wg-quick@wg0` has created the interface
- **THEN** unbound starts successfully and answers on the tunnel addresses once they exist

#### Scenario: Peer resolves through the tunnel
- **WHEN** a WireGuard peer queries `10.7.0.1` or `fd9c:a40e:a2a8::1`
- **THEN** unbound resolves the name
- **AND** a source outside loopback and the tunnel ranges is refused

### Requirement: unbound is the only DNSSEC validator
unbound SHALL validate DNSSEC using `auto-trust-anchor-file: /var/lib/unbound/root.key`, initialised by `unbound-anchor` when missing, so it follows root KSK rollovers by RFC 5011. systemd-resolved SHALL forward to `127.0.0.1` with `DNSSEC=no`, because its trust anchor is compiled in and cannot follow a rollover. `allow-downgrade` SHALL NOT be used: against unbound it validates in full.

#### Scenario: Root KSK rollover
- **WHEN** the root zone switches to a new KSK
- **THEN** unbound tracks the new key and lookups through the stub at `127.0.0.53` keep resolving instead of failing with `missing-key`

### Requirement: No fallback resolver
systemd-resolved SHALL use unbound as its only upstream, with the stub listener on, so that queries never leave the host through a DHCP-provided or other resolver.

#### Scenario: unbound stopped
- **WHEN** unbound is not running
- **THEN** system name resolution fails rather than falling back to another server

### Requirement: Hardened and private resolution
unbound SHALL enable QNAME minimisation, `harden-dnssec-stripped`, `harden-algo-downgrade`, `harden-large-queries`, `harden-short-bufsize`, `val-clean-additional` and `minimal-responses`, and hide its identity and version. It SHALL strip private addresses (RFC 1918, link-local, `fd00::/8`, `fe80::/10`, IPv4-mapped) from answers, and SHALL NOT narrow that guard to make room for the tunnel ranges.

#### Scenario: Rebinding attempt
- **WHEN** a public name resolves to an address in `10.0.0.0/8`
- **THEN** unbound removes that address from the answer

### Requirement: Cache sized for repeated local lookups
unbound SHALL use `msg-cache-size: 32m` and `rrset-cache-size: 64m` and enable `prefetch` and `prefetch-key`, so popular entries and their DNSSEC keys are renewed before they expire.

#### Scenario: Popular name close to expiry
- **WHEN** a frequently queried entry nears the end of its TTL
- **THEN** unbound refreshes it ahead of time and the next client is answered from cache

### Requirement: Statistics over a unix socket only
`unbound-control` SHALL be enabled on the unix socket `/run/unbound.ctl` with `control-use-cert: no`, and SHALL NOT listen on TCP port 8953, so control access is governed by file permissions and opens no network port.

#### Scenario: Reading statistics
- **WHEN** root runs `unbound-control stats`
- **THEN** the statistics are returned
- **AND** unbound listens on no TCP port besides 53

### Requirement: Configuration validated before installation
The role SHALL install `unbound.conf` only after `unbound-checkconf` accepts it, because unbound is the host's only resolver and refuses to start on a bad configuration.

#### Scenario: Template renders an invalid file
- **WHEN** the rendered configuration fails `unbound-checkconf`
- **THEN** the task fails and the running configuration is left untouched

### Requirement: No apt cache refresh in this role
The role SHALL NOT refresh the apt cache, because a refresh resolves the mirrors through the resolver this role repairs; a host with the packages installed SHALL get through the role without working DNS. Fresh hosts rely on `playbooks/apt.yml` having refreshed the cache.

#### Scenario: Resolver broken on the host
- **GIVEN** the systemd-resolved stub answers SERVFAIL
- **WHEN** `playbooks/dns.yml` runs
- **THEN** the install step succeeds without network access and the resolver configuration is deployed

### Requirement: unbound-resolvconf masked
The role SHALL mask and stop `unbound-resolvconf.service`, which cannot work on a systemd-resolved host (it attaches a DNS server to `lo`), so a package upgrade cannot re-enable it. If systemd still records the unit as failed, the role SHALL clear that with `systemctl reset-failed`, reporting no change on a converged host.

#### Scenario: Health check after deployment
- **WHEN** `systemctl list-units --state=failed` is run
- **THEN** `unbound-resolvconf.service` is not listed

### Requirement: Tunnel-only names resolve to the tunnel addresses
When `dns.vpn.enabled` is true, unbound SHALL answer each name in `dns.vpn.local_names` (for every served domain, e.g. `git.<domain>`) with `dns.vpn.server.ip4` and `ip6` instead of the public records, for every client it serves: WireGuard peers and the host itself. The public zones served by NSD keep the public addresses, which certificate issuance needs.

#### Scenario: Peer looks up the forge
- **WHEN** a WireGuard peer asks `10.7.0.1` for `git.<domain>`
- **THEN** the answer is `10.7.0.1` (A) and `fd9c:a40e:a2a8::1` (AAAA)

#### Scenario: The host looks up the forge
- **WHEN** a process on the host resolves `git.<domain>` through systemd-resolved
- **THEN** it gets the tunnel addresses, so local CI jobs reach the tunnel listener and not the public default server

#### Scenario: Outside resolver
- **WHEN** a resolver on the internet looks up `git.<domain>`
- **THEN** the authoritative answer from NSD is the host's public address

#### Scenario: Tunnel disabled
- **WHEN** `dns.vpn.enabled` is false
- **THEN** the rendered configuration contains no override for any name
