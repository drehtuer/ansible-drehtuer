# Tasks

## 1. Decide

- [ ] 1.1 Choose option 1, 2 or 3 from the proposal and record the decision and reason in the proposal.
- [ ] 1.2 Write the resulting requirement as a spec delta for `apt` (and for each other capability whose role changes).

## 2. Apply

- [ ] 2.1 Change the install tasks accordingly; keep `dns` without `update_cache` and keep `upgrade`'s own refresh.
- [ ] 2.2 Make the "run playbooks/apt.yml first" header comments in `playbooks/*.yml` match the decision (remove them under option 2).
- [ ] 2.3 Under option 2, drop the cache refresh from the molecule `prepare.yml` files that only exist for it.
- [ ] 2.4 Run `invoke lint`, `invoke test-static` and `invoke test-molecule`.

## 3. Verify

- [ ] 3.1 Reset `yuggoth` to a pristine image and run a single non-`apt` playbook (e.g. `playbooks/cron.yml`): under option 2 it succeeds; under option 1 it fails with the documented message, and `playbooks/site.yml` succeeds.
- [ ] 3.2 Run `invoke check-drift` against `carcosa` and confirm no unexpected changes.
