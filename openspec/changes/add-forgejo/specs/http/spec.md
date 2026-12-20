## ADDED Requirements

### Requirement: Catch-all on the tunnel addresses
When any name is served on the tunnel addresses only, `sites-enabled/default_server.conf` SHALL also be the `default_server` for port 443 on those addresses (`10.7.0.1`, `fd9c:a40e:a2a8::1`), with `ssl_reject_handshake` and without the `bind` parameter. A connection to a tunnel address is matched only against the servers that listen on that address, so without it the first tunnel vhost would answer every other name there with the shared certificate.

#### Scenario: Unknown name over the tunnel
- **WHEN** a WireGuard peer opens TLS to `10.7.0.1` with an SNI no tunnel vhost declares, or with none
- **THEN** the handshake is rejected

#### Scenario: Tunnel name over the tunnel
- **WHEN** a WireGuard peer opens TLS to `10.7.0.1` with SNI `git.<domain>`
- **THEN** it reaches the Forgejo vhost
