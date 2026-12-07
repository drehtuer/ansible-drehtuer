# Tasks

## 1. Implement

- [ ] 1.1 Decide `hastur`'s release (stay on 24.04 as the upgrade rehearsal guest until a newer LTS exists) and write the decision into the `vm.sh` header.
- [ ] 1.2 Set `yuggoth`'s `DEFAULT_RELEASE` to 26.04 in `.claude/skills/testlab/vm.sh` and rewrite the header comment.
- [ ] 1.3 Correct the release statements in `.claude/skills/testlab/SKILL.md` and `doc/TESTING.adoc`.
- [ ] 1.4 Run `invoke lint` (shellcheck covers `vm.sh`).

## 2. Verify

- [ ] 2.1 `vm.sh reset` without `LAB_VM_RELEASE` boots a 26.04 guest (`lsb_release -r` on `yuggoth`).
- [ ] 2.2 `lab.sh seed-certs`, then `invoke run-playbook --playbook=playbooks/site.yml --hosts=yuggoth`; every stage converges up to the known `notify_push:setup` blocker.
- [ ] 2.3 `lab.sh verify` passes, including the post-quantum checks.
