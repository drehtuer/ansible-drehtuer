# Join the Valheim server from a real client

## Why

Reachability is established as far as the host can show it: a probe from off the host arrived and was admitted, which the `DOCKER-USER` counter on the udp/2457 rule shows. But Valheim does not answer a raw Source query, so nothing short of a real client proves that a player can connect, pass the mod version checks, and play. The server is unlisted (`valheim.server.public: false`), so the only way in is Join by IP.

## What Changes

- From a real Valheim client outside the host's network, with the r2modman profile from `roles/valheim/drehtuer-valheim.r2z` imported, join `carcosa` by IP on UDP 2456 with the join password (vaulted as `valheim.server.password` in `inventories/group_vars/production/valheim.yml`).
- Confirm the client is admitted (Jotunn and ConditionalConfigSync accept the versions), the character spawns in the world `Yggdrasil`, and play works for a few minutes.
- Optionally confirm a vanilla client or one with a mismatched mod is turned away with a version message, which proves the check is active.

## Capabilities

### New Capabilities

None

### Modified Capabilities

None

## Impact

- Manual check from a player's machine. Depends on the profile being importable (change `hand-players-valheim-mod-list`).
- If the join fails, the places to look are `firewall.docker.published.udp` (2456-2458), the container log, and the client's BepInEx log.
