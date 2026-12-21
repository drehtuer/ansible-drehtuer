# Tasks

## 1. Implement

- [x] 1.1 Decide `hastur`'s release and write the decision into the `vm.sh` header: first kept on 24.04 as the upgrade rehearsal guest, then moved to 26.04 too (2026-12-21), since the 24.04 -> 26.04 upgrade has been rehearsed and production has made it.
- [x] 1.2 Set `yuggoth`'s `DEFAULT_RELEASE` to 26.04 in `.claude/skills/testlab/vm.sh` and rewrite the header comment.
- [x] 1.3 Correct the release statements in `.claude/skills/testlab/SKILL.md` and `doc/TESTING.adoc`.
- [x] 1.4 Run `invoke lint` (shellcheck covers `vm.sh`).

## 2. Verify

- [x] 2.1 `vm.sh reset` without `LAB_VM_RELEASE` boots a 26.04 guest (`lsb_release -r` on `yuggoth`).
- [x] 2.2 `lab.sh seed-certs`, then `invoke run-playbook --playbook=playbooks/site.yml --hosts=yuggoth`; every stage converges up to the known `notify_push:setup` blocker. 2026-12-21: on a pristine 26.04 guest it first stopped in `site-platform` at nsd, which could not start on a fresh install (fixed on its own branch, `fix-nsd-first-start`). With that fix, `site.yml` reached `cloud` and stopped at `notify_push:setup` (401 from `/push/test/cookie` this time), and `analytics`, `site-mail`, `site-security` and `site-ops` run afterwards all passed.
- [x] 2.3 `lab.sh verify` passes, including the post-quantum checks: 39 of 39, 2026-12-21.
