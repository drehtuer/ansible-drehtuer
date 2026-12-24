# Spec Delta

## ADDED Requirements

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
