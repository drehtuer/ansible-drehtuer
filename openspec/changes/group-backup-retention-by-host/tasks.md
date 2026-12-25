# Tasks

## 1. Implement

- [x] 1.1 Pass `--group-by host` and `--tag scheduled` to `restic forget` in `roles/backup/templates/backup-run.sh.j2`
- [x] 1.2 Describe it in `roles/backup/defaults/main.yml` and `doc/BACKUP.adoc`
- [x] 1.3 Run `invoke lint` and `invoke test-static`

## 2. Verify

- [ ] 2.1 On `yuggoth`, deploy `playbooks/backup.yml` and run `backup.service` twice with a path added to `backup.paths` in between: `restic forget --dry-run --group-by host --tag scheduled` with the configured policy reports one group and nothing left to remove. A snapshot taken by hand without the tag is still there
- [ ] 2.2 On `carcosa`, repeat the dry run and have the owner agree to the list of snapshots it removes
- [ ] 2.3 Deploy `playbooks/backup.yml` to `carcosa` (`--hosts=production`) and run `backup.service`: it succeeds, `restic snapshots` shows exactly the snapshots the dry run kept plus the new one, less any the new one displaces, and `restic check` finds no error
