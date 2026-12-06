# Tasks

## 1. Prove the profile

- [ ] 1.1 Confirm `roles/valheim/CLIENT_MODS.md` and `drehtuer-valheim.r2z` on `main` match the deployed pins (`invoke valheim-client-mods` leaves no diff).
- [ ] 1.2 Import `drehtuer-valheim.r2z` from file into a real r2modman and confirm every library and every-client mod installs at its pinned version, plus BepInExPack and the profile extras.
- [ ] 1.3 Start Valheim from that profile and confirm BepInEx loads every mod without failures.
- [ ] 1.4 If the import or start fails, fix the generator in `tasks.py`, regenerate, and repeat 1.2-1.3.

## 2. Hand it out

- [ ] 2.1 Send the players the link to `roles/valheim/CLIENT_MODS.md` on `main`, and point them at `roles/valheim/SETTINGS.md` for client-side settings such as `EnableMarkerShare`.
- [ ] 2.2 Confirm at least one player joins the server with the imported profile (see change `verify-valheim-client-join`).

## 3. Routine for later bumps

- [ ] 3.1 On every later `invoke valheim-mods --update`, send the players its `updated <name> to <version>` lines for the library and every-client groups before running `playbooks/valheim.yml`; `CLIENT_MODS.md` already tells them to re-import the profile with *Update existing profile*.
