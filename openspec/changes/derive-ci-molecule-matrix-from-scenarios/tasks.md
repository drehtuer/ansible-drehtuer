# Tasks

## 1. Implement

- [ ] 1.1 Add a discovery job to `.github/workflows/test.yml` that outputs the roles with a molecule scenario as a JSON list.
- [ ] 1.2 Make the *Molecule* job's matrix `fromJSON` of that output and remove the hand-kept list.
- [ ] 1.3 Remove the "add it to the CI matrix too" instruction from `doc/TESTING.adoc`.
- [ ] 1.4 Run `invoke lint` (actionlint, zizmor).

## 2. Verify

- [ ] 2.1 On the pull request, the *Molecule* jobs are exactly the seven roles.
- [ ] 2.2 On a throwaway branch, adding an empty-but-valid scenario directory to another role makes CI start a job for it without editing the workflow.
