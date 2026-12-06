# Tasks

## 1. Implement

- [ ] 1.1 Decide between one `site.yml` run and running the six `site-*.yml` stages in turn (so a failed `site-web` does not stop the later stages).
- [ ] 1.2 Replace the `PLAYBOOKS` array default in `cmd_deploy` accordingly; keep named-playbook runs and the lockout check.
- [ ] 1.3 Extend `VERIFY_UNITS`, `VERIFY_LISTEN` and `VERIFY_LOOPBACK` for the roles the array omitted.
- [ ] 1.4 Update `.claude/skills/testlab/SKILL.md` and `doc/TESTING.adoc`.
- [ ] 1.5 Run `invoke lint`.

## 2. Verify

- [ ] 2.1 On a pristine guest after `lab.sh seed-certs`, `lab.sh deploy` runs every role of `site.yml` and `fail2ban` is active afterwards without a restart.
- [ ] 2.2 `lab.sh verify` passes apart from the known `cloud` blocker.
