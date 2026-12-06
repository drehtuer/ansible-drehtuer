# Tasks

## 1. Decide

- [ ] 1.1 Choose where the unattended run executes (local schedule, CI with a lab-only vault, or rented instance) and record it in `design.md`.

## 2. Implement

- [ ] 2.1 Add a single `invoke` task that resets the guest, seeds certificates, deploys through `site.yml` and runs `lab.sh verify`, failing on any step.
- [ ] 2.2 Add the schedule or workflow chosen in 1.1.
- [ ] 2.3 Document it in `doc/TESTING.adoc` and the testlab skill; run `invoke lint`.

## 3. Verify

- [ ] 3.1 One unattended run completes on a pristine guest and reports PASS.
- [ ] 3.2 A deliberately broken change (for example `fail2ban` moved before `http` in a stage) makes the unattended run fail.
