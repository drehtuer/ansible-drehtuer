# Tasks

## 1. Decide

- [ ] 1.1 Settle the re-run semantics (design.md options a/b/c) and the seed weight, and record the decision in design.md
- [ ] 1.2 Add the resulting `spam` requirement for the seeding tool as a delta spec in this change and remove `skip_specs`

## 2. Implement

- [ ] 2.1 Add a seeding script template and deploy task to `roles/spam`, never run by the role, posting with flag `spam.fuzzy_flag` and reporting per message
- [ ] 2.2 Cover it in the static tests; run `invoke lint` and `invoke test`
- [ ] 2.3 Prove it on the lab (`yuggoth`): seed a small corpus, then a message with a seeded body scores `LOCAL_FUZZY_DENIED`

## 3. Seed production

- [ ] 3.1 Review `TrainSpam` on `carcosa` for misfiled legitimate mail
- [ ] 3.2 Deploy and run the tool once over `TrainSpam`; keep its report
- [ ] 3.3 Verify a new message reusing a seeded body scores `LOCAL_FUZZY_DENIED`
