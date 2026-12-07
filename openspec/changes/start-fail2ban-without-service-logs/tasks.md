# Tasks

## 1. Confirm the mechanism

- [ ] 1.1 On a 26.04 lab guest, confirm `skip_if_nologs` in the packaged fail2ban (`/etc/fail2ban/jail.conf`, `man jail.conf`) and that a jail with it and a missing log is skipped while the others start

## 2. Code

- [ ] 2.1 Add `skip_if_nologs: "true"` to the `options` of `dovecot`, `nginx-http-auth` and `nginx-404` in `roles/fail2ban/defaults/main.yml` and mirror it in `inventories/test/group_vars/all/fail2ban.yml`
- [ ] 2.2 Add a final block to `roles/fail2ban/tasks/main.yml`: ensure fail2ban enabled and started; read `fail2ban-client status` (read-only, also in check mode); reload when a configured jail is not running and its log exists; fail unless `fail2ban-client ping` answers; report skipped jails
- [ ] 2.3 `invoke lint` and `invoke test-static`

## 3. Verify

- [ ] 3.1 `LAB_VM_RELEASE=26.04 vm.sh reset`, then run `playbooks/fail2ban.yml` before `http.yml` and `imap.yml`: fail2ban is active with the nginx and dovecot jails skipped
- [ ] 3.2 Run `http.yml`, `imap.yml`, then `fail2ban.yml` again: all configured jails are running without a manual restart; `lab.sh verify` passes
- [ ] 3.3 Deploy to `production`; on `carcosa`, `fail2ban-client status` lists all eight jails and the run reports no change other than the new checks
