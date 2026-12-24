## MODIFIED Requirements

### Requirement: Router peers route only the tunnel
A router peer SHALL be generated with `new-peer-local.sh --lan <router-lan-address>/<prefix>`. Its configuration SHALL route only the tunnel network, never the server's public addresses, and use the router's own LAN address as `Address`, with no `DNS`, `MTU` or comments, in the shape the FRITZ!Box import accepts. Its inventory entry SHALL list that LAN under `networks`.

#### Scenario: Router peer
- **WHEN** a router imports a configuration generated with `--lan`
- **THEN** only traffic for the tunnel network goes through the tunnel and everything else uses the router's own line

## ADDED Requirements

### Requirement: Router peers carry IPv6 by their ULA network
A router that carries IPv6 in a WireGuard tunnel (FRITZ!OS 8.0 or later) SHALL be generated with `--lan6 <router-ula-address>/<prefix>` as well. Its configuration SHALL then add its ULA address to `Address` and `wireguard.network.ip6` to `AllowedIPs`, and its inventory entry SHALL list its ULA network under `networks`, never its global IPv6 prefix, which the provider can change.

#### Scenario: IPv6 from behind a router peer
- **WHEN** a machine behind such a router, holding an address in the router's ULA network, connects to the server's IPv6 tunnel address
- **THEN** the server accepts it, and the reply goes back through the tunnel to that router
