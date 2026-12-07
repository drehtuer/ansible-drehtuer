# Tasks

## 1. Preconditions

- [ ] 1.1 Confirm no host in `inventories/machines.yml` still runs 24.04 for `imap` (`move-testlab-vms-to-ubuntu-2604`, `move-molecule-images-to-ubuntu-2604` and `move-nyarlathotep-to-ubuntu-2604` archived), and that no further 24.04 -> 26.04 full-stack rehearsal on `hastur` is planned

## 2. Code

- [ ] 2.1 Move every explanatory comment from `dovecot-2.3.conf.j2` into the matching place in `dovecot-2.4.conf.j2`, then delete `dovecot-2.3.conf.j2`
- [ ] 2.2 In `roles/imap/tasks/main.yml`, render `dovecot-2.4.conf.j2` unconditionally and replace the version switch with an assertion that fails below 2.4 before the template task
- [ ] 2.3 Remove `imap.conf.ssl.ca` from `roles/imap/defaults/main.yml`, `roles/imap/meta/argument_specs.yml` and `inventories/test/group_vars/all/imap.yml`; remove `domain_aliases` from the role's argument_specs
- [ ] 2.4 Remove the remaining references to 2.3 in comments and argument_specs descriptions
- [ ] 2.5 `invoke lint` and `invoke test-static`

## 3. Verify

- [ ] 3.1 On `testlab_vm`, `invoke check-drift` for `imap` shows no change to the rendered configuration except comments, then deploy and confirm IMAP login, LMTP delivery, spam filing and a TrainSpam move still work (`lab.sh verify`)
- [ ] 3.2 On `carcosa`, `invoke check-drift` for `imap`, then deploy with `--hosts=production`; `doveconf -n` unchanged apart from comments
