# Tasks

## 1. Implement

- [x] 1.1 `new-peer-local.sh`: read the inventory through `ansible-inventory --output`, resolve references, decrypt vaulted values with `ansible-vault`.
- [x] 1.2 `new-peer-local.sh --lan`: router configuration and `networks` in the printed entry.
- [x] 1.3 `roles/wireguard`: `networks` in the template, the argument spec and the duplicate check; a router peer in the static test inventory.
- [x] 1.4 Generate `Cthugha`, `Hastur`, `Sho-Gath` and `M_HvP`; replace the production peer list.
- [x] 1.5 Run `invoke lint` and `invoke test-static`.

## 2. Deploy

- [x] 2.1 Generate `M_HvP` for the FRITZ!Box's real LAN, `192.168.89.1/24`.
- [x] 2.2 `invoke run-playbook --playbook=playbooks/wireguard.yml --hosts=production`.
- [x] 2.3 Import the new configurations: `show-peer.sh Sho-Gath --qr` for the phone, the `.conf` files on `Cthugha` and `Hastur` (replacing the old tunnels), `M_HvP.conf` through the FRITZ!Box's WireGuard import for another router. `Hastur` (a Windows PC) was not imported when the change was archived. Its import and handshake moved to `verify-wireguard-hastur-and-resolver`.

## 3. Verify

- [x] 3.1 `wg show wg0` on `carcosa` shows a recent handshake for all four peers. Three did (`Cthugha`, `Sho-Gath`, `M_HvP`); `Hastur`'s handshake moved to `verify-wireguard-hastur-and-resolver`.
- [x] 3.2 From a full-tunnel peer, the public address seen by the internet is `carcosa`'s, and names resolve through `10.7.0.1`. The public address was checked from `Sho-Gath` and `Cthugha`: both showed `carcosa`'s address in Falkenstein instead of the Munich line. Resolution through `10.7.0.1` moved to `verify-wireguard-hastur-and-resolver`.
- [x] 3.3 From a machine in the `M_HvP` LAN, `10.7.0.1` answers (ping, SSH), while its public address stays the FRITZ!Box's own.

## 4. Archive

- [x] 4.1 After `openspec archive rekey-wireguard-peers`, edit the Purpose of `openspec/specs/wireguard/spec.md` by hand: it says "full-tunnel ... personal devices", and a delta cannot change it. It should also name router peers joining their LAN with a split tunnel.
