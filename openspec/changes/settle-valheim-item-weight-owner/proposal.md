# Settle which Valheim mod owns item weights and stack sizes

## Why

`shudnal-ItemStacksItemWeights` and `TastyChickenLegs-DropMoreLoot` (both in the every-client group) can each change item weights, and both can change stack sizes. Two mods patching the same value are resolved by load order, not by intent: whichever loads last wins, silently. `roles/valheim/SETTINGS.md` already states the intended split - DropMoreLoot holds the weight (`percentofweight = 0.197` in `TastyChickenLegs.DropMoreLoot.cfg`, default `0.5`), ItemStacksItemWeights stays at its defaults, and stack sizes are left at DropMoreLoot's defaults - but it is hand-tuned on the host, not checked, and not owned by the repository.

## What Changes

- Confirm on `carcosa` that only one mod changes weights and only one changes stack sizes, matching `SETTINGS.md`.
- Decide which mod owns each value going forward:
  - keep weight in DropMoreLoot (status quo), or
  - move it to ItemStacksItemWeights (`WeightMultiplier` -> `Global: <x>` in `shudnal.ItemStacksItemWeights.yml`) and put DropMoreLoot's `percentofweight` back to `0.5`.
- Optionally make the choice reproducible: DropMoreLoot's `.cfg` is INI, so `percentofweight` can be an entry in `valheim_mod_settings` (section as the mod binds it, read from the generated file). ItemStacksItemWeights' YAML cannot be written with `ini_file`; owning it would need a different mechanism or the backup in change `back-up-valheim-mod-config`.
- Keep `SETTINGS.md` in step with whatever is decided.

## Capabilities

### New Capabilities

None

### Modified Capabilities

None until the decision is made. If `percentofweight` becomes repository-owned, the valheim requirement "Repository-owned mod settings" gains it as a further production key.

## Impact

- Host files under `/srv/valheim/config/bepinex`: `TastyChickenLegs.DropMoreLoot.cfg`, `shudnal.ItemStacksItemWeights.yml`.
- Possibly `roles/valheim/defaults/main.yml` (`valheim_mod_settings`), `roles/valheim/SETTINGS.md`.
- Every client receives the server's values through the mods' config sync; no client install changes.
