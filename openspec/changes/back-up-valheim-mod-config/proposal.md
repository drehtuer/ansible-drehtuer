# Back up the Valheim mods' own configuration

## Why

Everything under `/srv/valheim/config/bepinex` that is not a staged plugin is mod configuration tuned by hand on the host: the seeded WebMap file after its first start, and the settings of every other mod (carry weight and stack sizes, DropMoreLoot's `percentofweight`, raider levels, the Autosorter, ...; see `roles/valheim/SETTINGS.md`). Only the few keys in `valheim_mod_settings` are reproducible from the repository. The directory is not in `backup.paths`, so a lost host loses every hand-made setting, and a rebuild comes up with mod defaults. Only `/srv/valheim/config/worlds_local` is backed up today.

## What Changes

Decision still open - pick one (see `design.md`):

- **A. Back up the configuration only:** add `/srv/valheim/config/bepinex` to `backup.paths` in `inventories/group_vars/production/backup.yml` and exclude `/srv/valheim/config/bepinex/plugins` and `/srv/valheim/config/bepinex/patchers` in `backup.excludes` (absolute patterns, since the exclude file is global to every path).
- **B. Back up the whole directory**, staged plugins included.
- **C. Own more settings in the repository** through `valheim_mod_settings` instead of backing them up.

Whichever is chosen, document it beside the existing `worlds_local` entry in `backup.yml` and in `doc/BACKUP.adoc`, and make the valheim spec's backup requirement say what is and is not backed up.

## Capabilities

### New Capabilities

None

### Modified Capabilities

- `valheim`: the requirement "World save backed up, server zips not" gains the mod configuration once the option is chosen. Deferred until the decision is made, so no delta is written yet. The `backup` capability (owned elsewhere) gains a path.

## Impact

- `inventories/group_vars/production/backup.yml` (`backup.paths`, `backup.excludes`) for A or B; `roles/valheim/defaults/main.yml` (`valheim_mod_settings`) for C.
- `doc/BACKUP.adoc`.
- `openspec/specs/valheim/spec.md` once decided.
- Restic repository size: the staged plugins are around half a gigabyte; B adds them once, deduplicated afterwards.
