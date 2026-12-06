# Hand the Valheim players their mod list

## Why

The modded server on `carcosa` turns away any client that does not run the library and every-client mods at the server's exact versions (Jotunn and ConditionalConfigSync enforce it). The list players need is generated in the repository, but nobody has been sent it yet, and the r2modman profile has never been imported into a real r2modman, so it is unproven that a player can get to a matching client from it.

## What Changes

- Send the players the link to `roles/valheim/CLIENT_MODS.md` on `main` (it links the raw download of `roles/valheim/drehtuer-valheim.r2z`), once the current generated files are merged.
- Import `drehtuer-valheim.r2z` once into a real r2modman (Valheim > *Profiles* > *Import / Update* > *Import new profile* > *From file*) and confirm it installs every library and every-client mod at the pinned versions, plus BepInExPack and the profile extras, and that the game starts with them loaded.
- Fix the generator in `tasks.py` (`valheim_client_mods`, `r2modman_profile`) if the import fails; never hand-edit the generated files.
- Establish the routine for later bumps: `invoke valheim-mods --update` prints `updated <name> to <version>` for every pin it moved; that list is what players are sent, before the deploy, since every bump in the library or every-client groups is a bump for every player.

## Capabilities

### New Capabilities

None

### Modified Capabilities

None (the generator and the grouping are already specified in `openspec/specs/valheim/spec.md`; this change only exercises and distributes them).

## Impact

- `roles/valheim/CLIENT_MODS.md`, `roles/valheim/drehtuer-valheim.r2z`, `roles/valheim/SETTINGS.md` (read by players on GitHub, so Markdown).
- Possibly `tasks.py` if the profile import exposes a generator bug.
- No change on the host.
