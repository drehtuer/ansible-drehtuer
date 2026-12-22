## Context

fail2ban treats a missing `logpath` as a fatal configuration error for the whole server, not for the jail. The role defines three file-backed jails whose logs come from `roles/http` and `roles/imap`. The role's handlers only act on a changed package, filter or `jail.local`, and no task ensures the service is running.

## Goals / Non-Goals

**Goals:**
- fail2ban starts with whatever jails it can on any host, whatever order the playbooks ran in.
- A dead fail2ban fails the role run instead of passing silently.
- A jail skipped for a missing log comes up without manual intervention once the log exists.

**Non-Goals:**
- Playbook ordering in `playbooks/site*.yml` (the `host-build` capability) and the lab's playbook list (the `testing` capability).
- Making `roles/http` or `roles/imap` restart fail2ban.

## Decisions

Options considered:

1. **`skip_if_nologs = true` on the file-backed jails** (fail2ban's jail option for exactly this; believed available from fail2ban 1.1.0, which 26.04 ships - confirm in the packaged `jail.conf`/`jail.conf(5)` before relying on it; 24.04's 1.0.x may not know it). Set through each jail's `options`, which `jail.local.j2` already passes through, so no template change. The skipped jail does not start later by itself; something has to reload fail2ban once the log appears.
2. **The role touches the missing log files.** Rejected: `/var/log/nginx` does not exist before nginx is installed, and the right owner and mode (nginx's `www-data`/`adm`, Dovecot's `0600 root:root`) are those roles' knowledge, not this one's.
3. **`roles/http` and `roles/imap` notify a fail2ban restart when fail2ban is installed**, as `roles/firewall` does. Rejected as the primary fix: it spreads fail2ban knowledge into two more roles and still leaves a standalone `fail2ban.yml` run on a fresh host dead.
4. **Ordering only.** Already in `playbooks/site.yml`; necessary but not sufficient, as above.

Recommendation was option 1. **It is not available:** 26.04 ships fail2ban 1.1.0, which has no `skip_if_nologs` (no mention in its source or `jail.conf`), and with the option set the missing-log jail still stopped the whole server on a pristine lab guest, 2026-12-21.

**Decision: the role skips the jail itself.** A jail marked `optional_log: true` has its log checked (`stat`, read-only, so check mode renders the same file) before `jail.local` is written, and is written `enabled = false` while the log is missing. The first run after the log appears changes `jail.local`, and the reload handler enables the jail. This is close to option 2 without its flaw: the role never creates another role's log, it only reads whether it exists. `optional_log` is set on `dovecot`, `nginx-http-auth` and `nginx-404`; `recidive` reads fail2ban's own log and is not marked.

The final block of the role then

- ensures `fail2ban` is enabled and started (`ansible.builtin.systemd_service`, `state: started`), which also recovers a service that died on an earlier run;
- compares the jails `fail2ban-client status` reports with `fail2ban.jails` and fails when one is missing that was not disabled for a missing log, naming the disabled ones in its message;
- fails if `fail2ban-client ping` does not answer.

## Risks / Trade-offs

- [Silent skip] -> a skipped jail protects nothing; the final check must report skipped jails in the run output so a jail that never comes up is visible, and `lab.sh verify` should list them.
- [Version dependence] -> if `skip_if_nologs` is unknown to the installed fail2ban, check how it treats an unknown jail option before setting it unconditionally; gate it on the version if needed.
- [Check mode] -> the final status checks must run read-only in check mode (`check_mode: false`, `changed_when: false`) so `invoke check-drift` keeps working.

## Open Questions

None. `skip_if_nologs` is not in 26.04's fail2ban 1.1.0 (answered above).
