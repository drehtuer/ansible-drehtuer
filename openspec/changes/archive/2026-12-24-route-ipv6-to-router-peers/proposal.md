# Route IPv6 between the tunnel and router peers' LANs

## Why

The FRITZ!Box peer `M_HvP` routes only IPv4 to `carcosa`: `new-peer-local.sh --lan` writes router configurations IPv4-only, because FRITZ!OS was not known to carry IPv6 in an imported WireGuard connection. FRITZ!OS carries IPv6 inside a WireGuard tunnel from 8.0 on, in connections set up under 8.0 or later. The box runs 8.51. So machines behind it can reach the tunnel addresses, such as Forgejo at `git.<domain>`, over IPv4 only.

## What Changes

- `new-peer-local.sh` takes `--lan6 <router-ula-address>/<prefix>` after `--lan`. With it the router configuration gets:
  - the router's ULA address added to its `Address`;
  - the tunnel's IPv6 network (`wireguard.network.ip6`, `fd9c:a40e:a2a8::/64`) added to its `AllowedIPs`;
  - the router's ULA network as a second entry under `networks` in the printed inventory entry.
- The router's ULA network is used, never its global prefix:
  - the provider can change the global prefix, and `carcosa` would then route replies to a stale network;
  - a LAN machine picks its ULA as the source towards the tunnel's ULA (RFC 6724) only if it has one. On a FRITZ!Box that needs "Unique Local Addresses: always assign".
- `M_HvP` gets `fdc7:fe36:a4a6::/64` under `networks`, next to `192.168.89.0/24`.
- Its existing keys stay: the router configuration is rewritten from `roles/wireguard/keys/M_HvP.conf` with only `Address` and `AllowedIPs` changed. The connection on the box is then deleted and the file imported again, because a connection set up before 8.0, or edited in place, carries no IPv6.

## Not part of this change

The LAN's name for Forgejo. The Pi-hole in `ansible-pihole` answers `git.<domain>` with `10.7.0.1` only. An AAAA record for `fd9c:a40e:a2a8::1` belongs in that repository.
