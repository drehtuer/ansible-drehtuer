## MODIFIED Requirements

### Requirement: Refuse duplicate peer addresses
The role SHALL fail when two entries of `wireguard.peers` share an IPv4 or IPv6 address or a routed network (`networks`), since WireGuard would silently stop delivering traffic to one of them.

#### Scenario: Copy-pasted peer entry
- **WHEN** two peers are given the same tunnel address
- **THEN** the run fails before the configuration is written

#### Scenario: Two routers with the default LAN
- **WHEN** two router peers both list `192.168.178.0/24` in `networks`
- **THEN** the run fails before the configuration is written

### Requirement: AllowedIPs pins each peer to its own addresses
Each server-side `[Peer]` SHALL have `AllowedIPs` set to exactly that peer's `/32` and `/128`, plus the networks listed in its `networks` key, and nothing wider, so a packet from the peer with any other source address is dropped and wg-quick routes those networks to the peer.

#### Scenario: Spoofed source from a peer
- **WHEN** a peer sends a packet with a source address other than its own tunnel addresses or its listed networks
- **THEN** the server drops it

#### Scenario: Machine behind a router peer
- **WHEN** a machine in a router peer's listed LAN connects to the server's tunnel address
- **THEN** the server accepts it and the reply goes back through the tunnel to that router

### Requirement: Endpoint is a name with both address families
Peer configurations SHALL name the endpoint as `vpn.<domain>` (A and AAAA), never a literal address, so a device picks the family its network has, and SHALL carry `PersistentKeepalive = 25`. Device configurations SHALL also carry `AllowedIPs = 0.0.0.0/0, ::/0` (full tunnel), and those from `new-peer-local.sh` the udp/443 fallback endpoint as a commented alternative. Router configurations route only the tunnel network instead.

#### Scenario: Device on an IPv6-only network
- **WHEN** a peer connects from a network with no IPv4
- **THEN** it reaches the tunnel over IPv6 and gets working IPv4 through it, NATed by this host

### Requirement: Peers resolve through this host
Device configurations SHALL use the server's tunnel addresses (`wireguard.dns`) as their resolver, which the `dns` role serves with unbound, so the local network a device is on does not see its lookups. Router configurations SHALL carry no resolver, so the router's own name resolution does not depend on the tunnel.

#### Scenario: Roaming device
- **WHEN** a connected device looks up a name
- **THEN** the query goes through the tunnel to unbound on `10.7.0.1` or `fd9c:a40e:a2a8::1`

#### Scenario: Tunnel to a router is down
- **WHEN** the tunnel to a router peer is down
- **THEN** the router and the machines behind it still resolve names through their own resolver

## ADDED Requirements

### Requirement: Router peers route only the tunnel
A router peer SHALL be generated with `new-peer-local.sh --lan <router-lan-address>/<prefix>`. Its configuration SHALL route only the tunnel network (`wireguard.network.ip4`), never the server's public addresses, and use the router's own LAN address as `Address`, with no `DNS`, `MTU` or comments, in the shape the FRITZ!Box import accepts. Its inventory entry SHALL list that LAN under `networks`.

#### Scenario: Router peer
- **WHEN** a router imports a configuration generated with `--lan`
- **THEN** only traffic for the tunnel network goes through the tunnel and everything else uses the router's own line

### Requirement: Generator reads the inventory unmasked
`new-peer-local.sh` SHALL read the inventory without going through Ansible's displayed output, which ansible-core 2.22 and later mask wherever a vault-sourced value occurs, and SHALL decrypt the server key only into the pipe that derives its public half.

#### Scenario: Endpoint contains a vaulted value
- **WHEN** a vaulted value also occurs inside the domain
- **THEN** the generated configuration still names `vpn.<domain>` in full
