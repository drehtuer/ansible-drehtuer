# Tasks

## 1. Check the host

- [ ] 1.1 On `carcosa`, read the weight and stack settings in `/srv/valheim/config/bepinex/TastyChickenLegs.DropMoreLoot.cfg` and `shudnal.ItemStacksItemWeights.yml`; confirm only DropMoreLoot changes weight (`percentofweight`) and neither changes stack sizes away from its default, or note what differs.

## 2. Decide

- [ ] 2.1 Decide which mod owns item weight and which owns stack sizes, and whether the owning key moves into `valheim_mod_settings`.
- [ ] 2.2 Update `roles/valheim/SETTINGS.md` to the decision.

## 3. Apply and verify

- [ ] 3.1 If a key becomes repository-owned, add it to `valheim_mod_settings` with the exact section from the generated file, then `invoke lint` and `invoke test-static`.
- [ ] 3.2 Set the non-owning mod's overlapping values back to its defaults on the host, deploy `playbooks/valheim.yml` (or restart the stack), and confirm `invoke check-drift` is clean.
- [ ] 3.3 In game, confirm an item's weight matches the owning mod's setting (e.g. compare a known item's tooltip weight with vanilla times the configured factor).
