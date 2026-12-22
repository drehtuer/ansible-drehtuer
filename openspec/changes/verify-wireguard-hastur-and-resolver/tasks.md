# Tasks

## 1. Deploy

- [ ] 1.1 Import `roles/wireguard/keys/Hastur.conf` into the WireGuard client on `Hastur`, replacing the old tunnel.

## 2. Verify

- [ ] 2.1 `wg show wg0` on `carcosa` shows a recent handshake for `Hastur`.
- [ ] 2.2 From a full-tunnel peer (`Sho-Gath`, say), names resolve through `10.7.0.1`: a DNS leak test shows only `carcosa`'s resolver, not the local network's or the ISP's.
