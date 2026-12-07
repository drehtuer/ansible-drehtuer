# Tasks

## 1. Decide

- [ ] 1.1 Choose option A, B or A+C from `design.md` and record the choice in `design.md`.

## 2. Implement

- [ ] 2.1 Add the path (and, for A, the absolute excludes) to `inventories/group_vars/production/backup.yml`, with a comment beside the `worlds_local` entry saying why.
- [ ] 2.2 For C, add the chosen keys to `valheim_mod_settings` in `roles/valheim/defaults/main.yml` and mark them *(set by the repository)* in `roles/valheim/SETTINGS.md`.
- [ ] 2.3 Update `doc/BACKUP.adoc` and the valheim spec's backup requirement.
- [ ] 2.4 `invoke lint` and `invoke test-static` pass.

## 3. Verify on carcosa

- [ ] 3.1 Deploy `playbooks/backup.yml` (and `playbooks/valheim.yml` for C) to `carcosa`; `invoke check-drift` is clean afterwards.
- [ ] 3.2 After the next nightly run, `restic ls latest /srv/valheim/config/bepinex` lists the mod config files and, for A, no `plugins/` or `patchers/` entries.
- [ ] 3.3 Restore one config file from the snapshot to a scratch directory and compare it with the live file.
