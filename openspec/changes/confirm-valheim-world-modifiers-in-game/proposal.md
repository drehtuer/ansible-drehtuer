# Confirm the Valheim world modifiers in game

## Why

Production sets four world modifiers in `valheim.server.args` - `-modifier deathpenalty casual`, `-modifier resources muchmore`, `-modifier raids more`, `-modifier portals casual` - and the server logs `Setting world modifier: ...` for each on every start. The log shows what was requested, not what the running world reports to players. ServersideQoL_PortalProgression was removed because `portals casual` already lets ore and metal through portals, so that modifier in particular now carries the whole behaviour.

## What Changes

- In game, as an admin (a SteamID64 in `valheim.server.admin_ids`), open the `F5` console and confirm the world reports the four modifiers.
- Confirm in play that ore or metal bars pass through a portal.

## Capabilities

### New Capabilities

None

### Modified Capabilities

None (verification only; the modifiers are specified in the valheim requirement "World modifiers through server arguments").

## Impact

- Manual in-game check by an admin. No change on the host unless a modifier is found not to apply.
