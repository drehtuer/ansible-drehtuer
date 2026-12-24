# wireguard Specification

## Purpose

A dual-stack WireGuard VPN for a small fixed set of peers, terminated on this host. Personal devices use it as a full tunnel, through which they reach the internet, this host's resolver and each other; router peers join their LAN to it with a split tunnel, routing only the tunnel network through it, while this host routes their LAN back to them.

## Requirements

### Requirement: Tunnel interface from the inventory
The role SHALL install `wireguard-tools` only (the kernel module is in-tree, so no DKMS), write `/etc/wireguard/<wireguard.interface>.conf` (default `wg0`) from the inventory, and enable and start `wg-quick@wg0`. It SHALL listen on `wireguard.listen_port` (51820) with MTU `wireguard.mtu` (1420).

#### Scenario: Deploying the role
- **WHEN** `playbooks/wireguard.yml` runs on a host with a server key and peers in the inventory
- **THEN** `wg-quick@wg0` is enabled and running and listens on udp/51820
- **AND** a second run reports no change

### Requirement: Refuse to run without a server key
The role SHALL fail before writing anything when `wireguard.server.private_key` is empty, which is its default.

#### Scenario: Key missing from the inventory
- **WHEN** the role runs with an empty server private key
- **THEN** the run stops with a message pointing at `roles/wireguard/scripts/generate_keys.sh`

### Requirement: Refuse duplicate peer addresses
The role SHALL fail when two entries of `wireguard.peers` share an IPv4 or IPv6 address or a routed network (`networks`), since WireGuard would silently stop delivering traffic to one of them.

#### Scenario: Copy-pasted peer entry
- **WHEN** two peers are given the same tunnel address
- **THEN** the run fails before the configuration is written

#### Scenario: Two routers with the default LAN
- **WHEN** two router peers both list `192.168.178.0/24` in `networks`
- **THEN** the run fails before the configuration is written

### Requirement: Tunnel addressing
Peers SHALL be addressed from `10.7.0.0/24` and the RFC 4193 ULA `fd9c:a40e:a2a8::/64`, with the server at `.1`/`::1`. The server's `Address` lines SHALL carry the network prefix length, so the route covers every peer and peers can reach each other through this host. The IPv6 range SHALL NOT be a slice of the host's on-link global /64, which would need proxy NDP.

#### Scenario: Peer to peer
- **WHEN** one connected peer opens a connection to another peer's tunnel address
- **THEN** the traffic is routed through this host and arrives

### Requirement: AllowedIPs pins each peer to its own addresses
Each server-side `[Peer]` SHALL have `AllowedIPs` set to exactly that peer's `/32` and `/128`, plus the networks listed in its `networks` key, and nothing wider, so a packet from the peer with any other source address is dropped and wg-quick routes those networks to the peer.

#### Scenario: Spoofed source from a peer
- **WHEN** a peer sends a packet with a source address other than its own tunnel addresses or its listed networks
- **THEN** the server drops it

#### Scenario: Machine behind a router peer
- **WHEN** a machine in a router peer's listed LAN connects to the server's tunnel address
- **THEN** the server accepts it and the reply goes back through the tunnel to that router

### Requirement: Preshared key for every peer
Every peer SHALL have a `PresharedKey` in addition to its keypair, so traffic recorded today stays protected against a future attacker who can break Curve25519.

#### Scenario: Adding a peer
- **WHEN** a peer entry is added to `wireguard.peers`
- **THEN** it carries a vaulted `preshared_key` that is written into its `[Peer]` block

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

### Requirement: The role owns the interface and nothing else
`wg0.conf` SHALL NOT contain `PostUp`/`PostDown` firewall commands. Forwarding acceptance, masquerading and the udp/443 redirect SHALL come from the `firewall` role (with `firewall.wireguard.enabled`) and the peer resolver from the `dns` role (with `dns.vpn.enabled`); without both the tunnel comes up but no peer can complete a working connection.

#### Scenario: Firewall rules restored
- **WHEN** the firewall role restores its rules files
- **THEN** no VPN rule is lost or duplicated, since none was added outside them

### Requirement: Kernel forwarding for both families
The role SHALL set `net.ipv4.ip_forward=1` and `net.ipv6.conf.all.forwarding=1` persistently in `/etc/sysctl.d/99-wireguard.conf`, without relying on Docker to have set IPv4 forwarding. Before enabling IPv6 forwarding on a new host, the operator MUST confirm the default IPv6 route is static and `accept_ra` is 0, since forwarding makes the kernel ignore router advertisements.

#### Scenario: Docker absent
- **WHEN** Docker is removed or fails to start
- **THEN** peers still reach the internet because forwarding is set by this role

### Requirement: Private keys stay where they are used
The repository SHALL hold, per peer, only the public key and the vaulted preshared key. A device's private key SHALL be generated on the device (`new-peer.sh`), or, for a device that cannot run it, on the controller by `new-peer-local.sh` into the gitignored `roles/wireguard/keys/`, and SHALL never be committed. The server key SHALL be generated on the controller by `generate_keys.sh` and stored vaulted.

#### Scenario: Lost device configuration
- **WHEN** a peer's configuration is lost with its device or working copy
- **THEN** it is not reissued from the repository; the peer is re-keyed with the generator and its inventory entry replaced

#### Scenario: Showing a stored configuration
- **WHEN** `show-peer.sh <name> --qr` is run for a configuration in `roles/wireguard/keys/`
- **THEN** it prints the configuration as a QR code for the WireGuard app to scan

### Requirement: Both halves of a peer come from one command
A peer's device configuration and inventory entry SHALL be produced together by one generator run and never edited by hand, because nothing checks that they agree. Rotating the server key SHALL include updating the server public key in every device's configuration.

#### Scenario: Handshake never completes
- **WHEN** a configured device does not connect and the server shows no handshake
- **THEN** its public key and preshared key are compared against the inventory before the network is suspected

### Requirement: Tunnel secrets never reach output
`/etc/wireguard` SHALL be mode 0700 and `wg0.conf` mode 0600 `root:root`, written by a task with `no_log`, so `invoke check-drift --diff` does not print the server private key or any preshared key.

#### Scenario: Drift check
- **WHEN** the drift check runs with `--diff` and `wg0.conf` differs
- **THEN** the output reports the change without showing the file's content

### Requirement: Changes applied by restarting the interface
A configuration change SHALL restart `wg-quick@wg0` rather than apply `wg syncconf`, which would not reapply `Address`, `MTU` or routes. Administration SHALL NOT depend on the tunnel, so a tunnel that fails to come back cannot lock anyone out.

#### Scenario: MTU changed
- **WHEN** `wireguard.mtu` changes
- **THEN** the interface restarts and the new MTU is in effect

### Requirement: Router peers route only the tunnel
A router peer SHALL be generated with `new-peer-local.sh --lan <router-lan-address>/<prefix>`. Its configuration SHALL route only the tunnel network, never the server's public addresses, and use the router's own LAN address as `Address`, with no `DNS`, `MTU` or comments, in the shape the FRITZ!Box import accepts. Its inventory entry SHALL list that LAN under `networks`.

#### Scenario: Router peer
- **WHEN** a router imports a configuration generated with `--lan`
- **THEN** only traffic for the tunnel network goes through the tunnel and everything else uses the router's own line

### Requirement: Generator reads the inventory unmasked
`new-peer-local.sh` SHALL read the inventory without going through Ansible's displayed output, which ansible-core 2.22 and later mask wherever a vault-sourced value occurs, and SHALL decrypt the server key only into the pipe that derives its public half.

#### Scenario: Endpoint contains a vaulted value
- **WHEN** a vaulted value also occurs inside the domain
- **THEN** the generated configuration still names `vpn.<domain>` in full

### Requirement: Router peers carry IPv6 by their ULA network
A router that carries IPv6 in a WireGuard tunnel (FRITZ!OS 8.0 or later) SHALL be generated with `--lan6 <router-ula-address>/<prefix>` as well. Its configuration SHALL then add its ULA address to `Address` and `wireguard.network.ip6` to `AllowedIPs`, and its inventory entry SHALL list its ULA network under `networks`, never its global IPv6 prefix, which the provider can change.

#### Scenario: IPv6 from behind a router peer
- **WHEN** a machine behind such a router, holding an address in the router's ULA network, connects to the server's IPv6 tunnel address
- **THEN** the server accepts it, and the reply goes back through the tunnel to that router
