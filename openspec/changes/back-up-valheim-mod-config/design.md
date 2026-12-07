# Design: backing up the Valheim mod configuration

## Context

`/srv/valheim/config/bepinex` is the image's `BepInEx/config` (by symlink) and also the staging area for mods. It holds three kinds of content:

- `plugins/<package>/` and `patchers/<package>/` - staged by `thunderstore_package` from pinned, checksummed zips. Fully reproducible from `valheim_mods`.
- Config files BepInEx writes for each plugin (`*.cfg`), plus some mods' own formats (ItemStacksItemWeights uses `shudnal.ItemStacksItemWeights.yml`) and generated reference files (`Items stacks and weights.txt`). Tuned by hand; not reproducible except for the keys in `valheim_mod_settings`.
- Files a package shipped under `config/`, tracked by hash in the state files under `/srv/valheim/config/thunderstore`.

The WebMap's runtime data (`map_data/`) is not here: it lives in the install tree under `data_dir`, and is redrawn from the world.

## Goals / Non-Goals

**Goals:** a rebuilt host comes up with the same mod settings; restoring is a restic restore of a known path.

**Non-Goals:** backing up the staged plugins for their own sake (they come from the pins); backing up the server's hourly world zips (deliberately excluded already).

## Decisions

Open. Options:

- **A. Config only (recommended starting point).** `backup.paths += /srv/valheim/config/bepinex`, `backup.excludes += /srv/valheim/config/bepinex/plugins, /srv/valheim/config/bepinex/patchers`. Small, changes rarely, deduplicates well. Restore: restore the path, then run `playbooks/valheim.yml`, which restages the plugins.
- **B. Whole directory.** Simpler, no excludes to keep in step; costs the plugins once in the repository and on every pin change.
- **C. Repository-owned settings.** Move every tuned value into `valheim_mod_settings`. Makes settings reviewable, but `ini_file` only works for INI-style `.cfg` files - ItemStacksItemWeights' YAML cannot be owned this way - and it requires reading the right section for every key. Can complement A rather than replace it.

## Risks / Trade-offs

- Restic exclude patterns are global to every backed-up path; use absolute paths so `plugins` elsewhere is not excluded.
- A restored config file is rewritten by BepInEx on start but keeps its values, so restore order does not matter.
- Config files of mods later removed linger in the backup; harmless.

## Open Questions

- A, B or A+C?
