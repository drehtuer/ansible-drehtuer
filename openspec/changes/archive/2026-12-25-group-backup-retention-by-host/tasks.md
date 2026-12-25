# Tasks

## 1. Implement

- [x] 1.1 Pass `--group-by host` and `--tag scheduled` to `restic forget` in `roles/backup/templates/backup-run.sh.j2`
- [x] 1.2 Describe it in `roles/backup/defaults/main.yml` and `doc/BACKUP.adoc`
- [x] 1.3 Run `invoke lint` and `invoke test-static`

## 2. Verify

- [x] 2.1 On `yuggoth`, deploy `playbooks/backup.yml` and run `backup.service` twice with a path added to `backup.paths` in between: `restic forget --dry-run --group-by host --tag scheduled` with the configured policy reports one group and nothing left to remove. A snapshot taken by hand without the tag is still there
  - Verified 2026-12-25, with 40 backdated daily snapshots of another set of paths and two untagged ones, one of them later than that day's backup.
  - The old script left 23 scheduled snapshots, 18 of them in the frozen group, and a second run removed none. The first run of the new one brought them to 20, as its dry run had said.
  - The path set was changed by moving `/etc/letsencrypt` away for the second run, not by adding a path. Afterwards the dry run reported one group and nothing to remove.
  - Both untagged snapshots were kept, and `restic check` found no error.
- [x] 2.2 On `carcosa`, repeat the dry run and have the owner agree to the list of snapshots it removes
- [x] 2.3 Deploy `playbooks/backup.yml` to `carcosa` (`--hosts=production`) and run `backup.service`: it succeeds, `restic snapshots` shows exactly the snapshots the dry run kept plus the new one, less any the new one displaces, and `restic check` finds no error
  - Verified 2026-12-25: the dry run right before the deploy listed the 22 snapshots the owner had agreed to. The run removed those and that day's earlier snapshot, which the new one replaced, and kept 24. `restic check` found no error, and `invoke check-drift` reports no change.
  - Pruning freed 9.5 MiB, not the 0.7 GiB estimated from the dry run: restic leaves some unused data in packs that are otherwise in use.
