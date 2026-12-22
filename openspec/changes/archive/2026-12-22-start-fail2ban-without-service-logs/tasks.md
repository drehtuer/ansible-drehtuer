# Tasks

## 1. Confirm the mechanism

- [x] 1.1 On a 26.04 lab guest, confirm `skip_if_nologs` in the packaged fail2ban (`/etc/fail2ban/jail.conf`, `man jail.conf`) and that a jail with it and a missing log is skipped while the others start Result, 2026-12-21: not available. 26.04 ships fail2ban 1.1.0-9, whose source and `jail.conf` have no `skip_if_nologs`; with it set, the missing nginx log still stopped the whole server. Replaced by the role-side `optional_log` (design.md).

## 2. Code

- [x] 2.1 Add `skip_if_nologs: "true"` to the `options` of `dovecot`, `nginx-http-auth` and `nginx-404` in `roles/fail2ban/defaults/main.yml` and mirror it in `inventories/test/group_vars/all/fail2ban.yml` Done as `optional_log: true` on those three jails instead (see 1.1), with `jail.local.j2` writing them `enabled = false` while their log is missing.
- [x] 2.2 Add a final block to `roles/fail2ban/tasks/main.yml`: ensure fail2ban enabled and started; read `fail2ban-client status` (read-only, also in check mode); reload when a configured jail is not running and its log exists; fail unless `fail2ban-client ping` answers; report skipped jails The reload for a newly present log comes from `jail.local` changing; the final check fails on any missing jail that was not disabled for its log.
- [x] 2.3 `invoke lint` and `invoke test-static`

## 3. Verify

- [x] 3.1 `LAB_VM_RELEASE=26.04 vm.sh reset`, then run `playbooks/fail2ban.yml` before `http.yml` and `imap.yml`: fail2ban is active with the nginx and dovecot jails skipped Result: active with 5 jails, `dovecot`, `nginx-http-auth` and `nginx-404` reported disabled; a second run `changed=0`.
- [x] 3.2 Run `http.yml`, `imap.yml`, then `fail2ban.yml` again: all configured jails are running without a manual restart; `lab.sh verify` passes Result: after `dns`, `database`, `http` and `site-mail`, the next `fail2ban.yml` run enabled all 8 jails without a restart, the one after reported `changed=0`, and a check-mode run `changed=0` too. `lab.sh verify` was not run on this partial stack.
- [x] 3.3 Deploy to `production`; on `carcosa`, `fail2ban-client status` lists all eight jails and the run reports no change other than the new checks Result, 2026-12-22: a check-mode run first showed only the deploy stamp. The deploy reported `changed=1` (the stamp) and `failed=0`. Afterwards, `fail2ban-client status` lists all 8 jails (`dovecot`, `nginx-404`, `nginx-http-auth`, `postfix`, `postfix-auth`, `postfix-auth-unknown-user`, `recidive`, `sshd`), and `fail2ban-client ping` answers.
