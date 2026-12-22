# Start fail2ban on a host built from scratch

## Why

fail2ban refuses to start *as a whole* when any jail's log file is missing ("Failed during configuration: Have not found any log file for nginx-http-auth jail", then `status=255/EXCEPTION`). Three jails read files that other roles create: `nginx-http-auth` (`/var/log/nginx/error.log`) and `nginx-404` (`/var/log/nginx/access.log`) from `roles/http`, and `dovecot` (`/var/log/dovecot.log`, from `log_path` in `roles/imap`). On a host built from nothing, a `fail2ban` run before `http` and `imap` leaves the service dead.

`playbooks/site.yml` now runs `fail2ban` after the web and mail stacks (that ordering belongs to the `host-build` capability), but the role itself is still fragile:

- Run on its own (`playbooks/fail2ban.yml`), or in any order other than `site.yml`'s, it still leaves fail2ban dead. `.claude/skills/testlab/lab.sh`'s `PLAYBOOKS` array still runs `fail2ban` eighth, before `http`, `mail` and `imap`, which is how every from-scratch lab deploy ended with fail2ban dead.
- Nothing recovers it: the `Restart fail2ban` handler fires only when the package install changes, and `Reload fail2ban` only when a filter or `jail.local` changes. A second run with unchanged configuration leaves the dead service dead and reports success. A manual restart once the logs exist fixes it; nothing in the repo does that.

## What Changes

- Let fail2ban start with a jail's log missing, skipping only that jail. fail2ban 1.1.0 on 26.04 has no `skip_if_nologs`, so the role does it: jails marked `optional_log` are written disabled while their log is missing (see design.md).
- End every role run with fail2ban enabled, started and answering `fail2ban-client ping`, and bring a previously skipped jail up once its log exists.
- Not here: running the lab through `playbooks/site.yml` instead of `lab.sh`'s own order is `deploy-lab-through-site-playbook`; the ordering itself is the `host-build` requirement "fail2ban follows the roles that create its log files". This change makes the role survive any order.

## Capabilities

### New Capabilities

None

### Modified Capabilities

- `fail2ban`: a missing log skips one jail instead of stopping the service; the role guarantees a running fail2ban at the end of each run.

## Impact

- `roles/fail2ban/defaults/main.yml` (`optional_log` on three jails), `roles/fail2ban/templates/jail.local.j2`, `roles/fail2ban/meta/argument_specs.yml`, `roles/fail2ban/tasks/main.yml` (final state and check), possibly `roles/fail2ban/handlers/main.yml`; `inventories/test/group_vars/all/fail2ban.yml` mirrors the defaults.
- Verified on a from-scratch lab guest (`LAB_VM_RELEASE=26.04 vm.sh reset`, then `fail2ban.yml` before `http.yml`), then on `carcosa`, where the result must be a no-op apart from the new check.
- No maintenance window. On `carcosa` all logs exist, so no jail is skipped.
