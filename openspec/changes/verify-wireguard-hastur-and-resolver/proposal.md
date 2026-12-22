# Verify WireGuard on Hastur and the tunnel resolver

## Why

`rekey-wireguard-peers` was archived on 2026-12-22, before two of its checks were done:

- `Hastur`, a Windows PC, had not imported its new configuration, so `wg show wg0` on `carcosa` showed no handshake for it. The owner accepted it without its own check, because it uses the same setup as `Cthugha`, whose tunnel works.
- The second half of that change's task 3.2, names resolving through `10.7.0.1` from a full-tunnel peer, was not checked separately. Only the public address was.

This change keeps both in `openspec list` until they are checked on the host.

## What Changes

Nothing in the roles or the inventory. The new keys and the server configuration are already deployed. This change only imports `Hastur`'s configuration and checks the outcome.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. The behavior is already in `openspec/specs/wireguard/spec.md`.

## Impact

- `Hastur`: its old tunnel is replaced by `roles/wireguard/keys/Hastur.conf`.
- No change to `carcosa`.
