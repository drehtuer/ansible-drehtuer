# Tasks

## 1. Generator and inventory

- [x] 1.1 Add `--lan6` to `roles/wireguard/scripts/new-peer-local.sh`: check that the value is an address in `fc00::/7` with a prefix of at most 64; add it to `Address`, `wireguard.network.ip6` to `AllowedIPs`, and its network to `networks`. Verify: `invoke lint` passes and `bash -n` accepts the script.
- [x] 1.2 Add `fdc7:fe36:a4a6::/64` to `M_HvP`'s `networks` in `inventories/group_vars/production/wireguard.yml`. Verify: `invoke test-static` passes (the duplicate-address check included).

## 2. Production

- [x] 2.1 Deploy `playbooks/wireguard.yml` to `testlab_vm`, then to `production`. Verify on `carcosa`: `wg show wg0 allowed-ips` lists `fdc7:fe36:a4a6::/64` for `M_HvP`, and `ip -6 route show dev wg0` has a route for it.
  - Done from `4094908`: `yuggoth` and `hastur` ok, failed=0, only the deploy stamp changed. On `carcosa` the interface configuration changed and `wg-quick@wg0` restarted; a second run changed nothing. `wg show wg0 allowed-ips` lists `10.7.0.5/32 fd9c:a40e:a2a8::5/128 192.168.89.0/24 fdc7:fe36:a4a6::/64` for `M_HvP`, and `ip -6 route show dev wg0` has `fdc7:fe36:a4a6::/64`. The FRITZ!Box, still on its IPv4-only configuration, reconnected within three minutes, and IPv4 from its LAN to `10.7.0.1` answers again. IPv6 from its LAN does not yet: the box routes `fd9c:a40e:a2a8::/64` only after task 2.2. A LAN machine already picks its ULA (`fdc7:fe36:a4a6:0:…`) as the source towards `fd9c:a40e:a2a8::1`.
- [x] 2.2 Rewrite `roles/wireguard/keys/M_HvP.conf` with the router's ULA address in `Address` and `fd9c:a40e:a2a8::/64` in `AllowedIPs`, keeping the keys. On the FRITZ!Box, delete the WireGuard connection to `carcosa` and import the file again. Verify: the connection comes up, and IPv4 from the LAN still reaches `10.7.0.1`.
  - Done on 2026-12-23: `M_HvP.conf` rewritten with `192.168.89.1/24, fdc7:fe36:a4a6::d624:ddff:febe:cf3f/64` and `10.7.0.0/24, fd9c:a40e:a2a8::/64`, imported again; the box lists both networks and the connection comes up. IPv4 kept working: LAN to `10.7.0.1` answers, and `carcosa` reaches `192.168.89.44` through `wg0`. An address of `/128` instead of `/64` made no difference.
- [x] 2.3 Verify IPv6 from a machine behind the FRITZ!Box: `ping fd9c:a40e:a2a8::1` answers, and `curl -6 --resolve git.drehtuer.net:443:[fd9c:a40e:a2a8::1] https://git.drehtuer.net/` returns the Forgejo sign-in page.
  - Done on 2026-12-24, once the FRITZ!Box's IPv6 connectivity was switched from "use native IPv4 connection" to "use native IPv6 connection". Before that, `carcosa`'s pings to the Pi-hole's ULA arrived (its `Icmp6InEchos` and `Icmp6OutEchoReplies` both rose by five) but no reply came back into the tunnel. After: from the LAN, `ping fd9c:a40e:a2a8::1` answers on this machine and on the Pi-hole, and the `curl -6` returns 200 from `fd9c:a40e:a2a8::1`; from `carcosa`, the Pi-hole's and the box's ULA addresses both answer.
