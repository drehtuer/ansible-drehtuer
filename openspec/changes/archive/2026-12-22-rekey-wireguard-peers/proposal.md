# Re-key the WireGuard peers and join the M_HvP LAN

## Why

The device configurations of the three production peers lived only in the gitignored `roles/wireguard/keys/` of a controller that no longer exists, so none of them can be shown again or carried to a reinstalled device. A fourth site, the FRITZ!Box `M_HvP`, should reach `carcosa` through the tunnel without sending the rest of its traffic there.

Generating the replacements also showed that `new-peer-local.sh` no longer works with ansible-core 2.22: Ansible now masks every vault-sourced value as `$REDACTED$` in its output, including inside other strings, so the ad-hoc `debug` the script read the inventory through returned a masked server key and a masked endpoint (`vpn.$REDACTED$.net`).

## What Changes

- `new-peer-local.sh` reads the inventory with `ansible-inventory --host <host> --output <tempfile>` (the `--output` file is not masked), follows bare `{{ var }}` references itself and decrypts vaulted values with `ansible-vault decrypt --output -` straight into `wg pubkey`.
- `new-peer-local.sh ... --lan <router-lan-address>/<prefix>` generates a router configuration for the FRITZ!Box import: `Address` is the router's own LAN address, `AllowedIPs` is the tunnel network `10.7.0.0/24` only, no `DNS`, no `MTU`, no comments, IPv4 only. The printed inventory entry carries the LAN as `networks`.
- `wireguard.peers[].networks` (optional, default `[]`): added to that peer's server-side `AllowedIPs`, so `carcosa` accepts traffic from the router's LAN and wg-quick routes the LAN back into the tunnel. The duplicate-address check covers networks too.
- New keys and preshared keys for `Cthugha` (renamed from the misspelt `Chtugha`), `Hastur`, `Sho-Gath`, and a new peer `M_HvP` (`10.7.0.5`, LAN `192.168.89.0/24`, router address `192.168.89.1`), in `inventories/group_vars/production/wireguard.yml`. The server key is unchanged, so its public half in the configurations is the same as before.

## Capabilities

### Modified Capabilities

- `wireguard`: router peers with a routed LAN and a split tunnel; the generator works with ansible-core 2.22.

## Impact

- Deploying `playbooks/wireguard.yml` to `production` replaces all three existing peers' keys: a device still on its old configuration stops connecting until the new one is installed. Install the new configurations on the devices at the same time.
- The firewall needs no change: `FORWARD -i wg0` already accepts what comes out of the tunnel, and `INPUT` is not interface-specific. The LAN is not masqueraded, which is fine because the router sends only tunnel-bound traffic.
- Verified on `carcosa`; the lab has no peers to hand out.
