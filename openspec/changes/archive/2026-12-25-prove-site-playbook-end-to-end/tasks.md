# Tasks

## 1. Unblock

- [x] 1.1 Complete `openspec/changes/sign-lab-certificates-with-local-ca/`.
- [x] 1.2 On a 26.04 guest, run `playbooks/cloud.yml` and check whether `notify_push:setup` still fails with the Redis "Response type not string compatible" error; if so, find and fix its cause (in `roles/cloud` or `roles/database`) in a change of its own. It was the daemon reading another Redis database than Nextcloud; fixed with `--glob-config` in `roles/cloud`.

## 2. Verify

- [x] 2.1 `LAB_VM_RELEASE=26.04 .claude/skills/testlab/vm.sh reset` (or the default once 26.04 is it), then `lab.sh seed-certs`.
- [x] 2.2 `invoke run-playbook --playbook=playbooks/site.yml --hosts=yuggoth` completes in one run with `failed=0` for every play.
- [x] 2.3 `lab.sh verify` passes with every check green, and `systemctl list-units --state=failed` is empty.
- [x] 2.4 A second `site.yml` run reports no changes beyond the known non-idempotent tasks, if any, each named.
