# fail2ban Specification

## Purpose

fail2ban bans addresses that fail authentication or probe the host, across SSH, SMTP, SMTP-AUTH, IMAP/ManageSieve and the nginx vhosts, with jails driven entirely from the `fail2ban.jails` inventory.

## Requirements

### Requirement: Jails rendered from inventory
The role SHALL install fail2ban (without recommends) and SHALL template `/etc/fail2ban/jail.local` from `fail2ban.jails`, enabling each listed jail with its `port`, `filter`, `backend`, optional `logpath`, its own `bantime`/`findtime`/`maxretry` or the `fail2ban.defaults` (1h, 10m, 5), and any extra `options` key/value lines. A changed filter or `jail.local` SHALL reload fail2ban.

#### Scenario: Jail added to inventory
- **WHEN** a jail is added to `fail2ban.jails` and the role runs
- **THEN** `jail.local` carries an enabled section for it and fail2ban is reloaded

### Requirement: Jail set
The role's default `fail2ban.jails`, which production uses unchanged, SHALL be `recidive`, `sshd`, `postfix`, `postfix-auth`, `postfix-auth-unknown-user`, `dovecot`, `nginx-http-auth` and `nginx-404`.

#### Scenario: Status
- **WHEN** `fail2ban-client status` runs on the production host
- **THEN** it lists exactly those eight jails

### Requirement: Backend matches how the service logs
Each jail's `backend` SHALL match where its service actually logs: `systemd` (the journal) for `sshd` and the three `postfix*` jails, and `auto` with a `logpath` for services that log to files (`dovecot` via the `imap` role, `nginx-*` via the `http` role, `recidive` via fail2ban's own log). A journal-backed jail on a file-logging service silently matches nothing, so this pairing is part of the contract.

#### Scenario: File-logging service
- **WHEN** a jail is defined for Dovecot
- **THEN** it uses `backend: auto` with `logpath: /var/log/dovecot.log`, the path the `imap` role sets as `log_path`

### Requirement: Escalation for repeat offenders
The `recidive` jail SHALL read `/var/log/fail2ban.log` and ban an address banned 3 times within 1 day for 1 week on every port, so a returning scanner is not merely banned for an hour again.

#### Scenario: Third ban in a day
- **WHEN** an address is banned for the third time within a day by any jail
- **THEN** `recidive` bans it on all ports for a week, SSH included

### Requirement: SSH filter in aggressive mode
The `sshd` jail SHALL use `filter = sshd[mode=aggressive]` against the journal, so that scanners that probe a name and disconnect, or fail the key exchange, are counted on a key-only SSH server; a legitimate login never produces those lines and resets the address's count.

#### Scenario: Pre-authentication probe
- **WHEN** an address repeatedly connects and disconnects before authenticating
- **THEN** the `sshd` jail counts those attempts and bans it after five within ten minutes

### Requirement: Postfix journal match
Every jail reading Postfix from the journal SHALL set `journalmatch = _SYSTEMD_UNIT=postfix@-.service` as a jail option, because the packaged filter's `postfix.service` is only a wrapper unit on Debian and Ubuntu that logs no failures. fail2ban combines this with the filter's own match (an OR), so the override widens rather than replaces it.

#### Scenario: Effective match
- **WHEN** `fail2ban-client status postfix` is run
- **THEN** the journal match covers `_SYSTEMD_UNIT=postfix@-.service`

### Requirement: Filter modes set in the filter name
A filter mode SHALL be passed as a filter parameter in the jail's `filter` (`postfix[mode=normal]`, `postfix[mode=auth]`, `sshd[mode=aggressive]`), never as a `mode` option in the jail section, where fail2ban silently ignores it.

#### Scenario: Two modes of one filter
- **WHEN** `fail2ban-client get postfix failregex` and `fail2ban-client get postfix-auth failregex` are compared
- **THEN** they differ, and only `postfix-auth`'s mentions SASL

### Requirement: SMTP delivery rejects and SMTP-AUTH failures in separate jails
SMTP delivery rejects (`postfix`, mode `normal`) and SMTP-AUTH failures (`postfix-auth`, mode `auth`) SHALL be two jails over the same journal, both on `smtp,submission`, because the postfix filter selects one mode's patterns rather than combining them.

#### Scenario: SASL failure
- **WHEN** a client fails SMTP-AUTH
- **THEN** `postfix-auth` counts it and `postfix` does not

### Requirement: Unknown SASL usernames banned on first failure
The `postfix-auth-unknown-user` jail SHALL ban for 4 weeks, on the first failure, any address whose SMTP-AUTH failure names a user outside `fail2ban.sasl_usernames`, with any domain part accepted because Dovecot discards it. Its filter SHALL be a role template; `sasl_usernames` SHALL default to the `users` role's accounts whose password is not locked (`!`) or empty (`*`), so the names cannot drift from the accounts and stay in the vaulted inventory.

#### Scenario: Guessed name
- **WHEN** a client fails SMTP-AUTH as `office@drehtuer.net` and no account `office` has a password
- **THEN** its address is banned from `smtp,submission` for four weeks at once

#### Scenario: Real name, wrong password
- **WHEN** a client fails SMTP-AUTH under a name in `sasl_usernames`
- **THEN** this jail ignores it and only `postfix-auth`'s threshold applies

#### Scenario: Misconfigured client
- **WHEN** the owner's mail client is set up with a wrong username
- **THEN** the owner's address is banned, and `fail2ban-client set postfix-auth-unknown-user unbanip <ip>` or the fail2ban UI lifts it

### Requirement: Custom filters deployed before jails
The role SHALL deploy the filters the package does not ship (`filter.d/nginx-404.conf`, matching the `main` log format of the `http` role, and the templated `postfix-auth-unknown-user.conf`) before `jail.local`, so no jail references a missing filter.

#### Scenario: First run
- **WHEN** the role runs on a host without the custom filters
- **THEN** the filters exist before `jail.local` enables the jails using them

### Requirement: Web probing jails
The `nginx-http-auth` jail SHALL read `/var/log/nginx/error.log` and the `nginx-404` jail SHALL read `/var/log/nginx/access.log` (tolerating 20 404s in the window) on `https`. Basic-auth failures are logged only when credentials are submitted, so the 401 challenge alone never counts.

#### Scenario: Bot probes paths
- **WHEN** an address requests more than 20 missing paths within ten minutes
- **THEN** `nginx-404` bans it from HTTPS for an hour

### Requirement: Forgejo API lookups not counted
The `nginx-404` filter SHALL ignore 404 answers to paths below `/api/v1/` on the Forgejo name (`git.<domain>`), because its API clients regularly look up objects that do not exist and the name answers on the WireGuard tunnel only. Any other missing page on that name, and the same path on any other name, SHALL count.

#### Scenario: Dry run of ansible-forgejo
- **WHEN** a client on the tunnel gets more than 20 404s below `/api/v1/` of `git.<domain>` within ten minutes
- **THEN** `nginx-404` does not ban it

#### Scenario: Same path on a public name
- **WHEN** an address gets more than 20 404s below `/api/v1/` of another name within ten minutes
- **THEN** `nginx-404` bans it

### Requirement: Log files are created by other roles
The role SHALL NOT create the log files its file-backed jails read: `/var/log/nginx/error.log` and `access.log` come from the `http` role and `/var/log/dovecot.log` from the `imap` role. A missing log file SHALL skip only the jail that reads it, never stop fail2ban as a whole, and the skipped jail SHALL be started by the first run of the role after its log exists.

#### Scenario: Host without nginx logs
- **GIVEN** the `http` role has not yet run on the host
- **WHEN** the `fail2ban` role runs
- **THEN** fail2ban is active with every jail whose log exists, and `nginx-http-auth` and `nginx-404` are reported as skipped

#### Scenario: Logs appear later
- **GIVEN** fail2ban runs with the nginx jails skipped
- **WHEN** the `http` role has created the nginx logs and the `fail2ban` role runs again
- **THEN** `fail2ban-client status` lists all configured jails

### Requirement: No address exemptions
`jail.local` SHALL carry no `ignoreip`; the administrator's own addresses are banned like any other, since an exemption would apply to every jail. Manual SMTP testing (relay probes, bad sender domains) from a workstation therefore earns a ban on `smtp,submission`, lifted with `fail2ban-client unban <ip>`.

#### Scenario: Administrator tests relaying
- **WHEN** the administrator sends several relay probes to port 25 from home
- **THEN** the `postfix` jail bans that address

### Requirement: Ban action left to the package
The role SHALL NOT set a ban action. The packaged default (nftables on this host) applies, so fail2ban's chains live in the nft ruleset and are not flushed by the `firewall` role's `iptables-restore`.

#### Scenario: Firewall rules restored
- **WHEN** the `firewall` role restores its iptables rules
- **THEN** existing fail2ban bans remain in force

### Requirement: Stable runtime directory
The role SHALL install a `fail2ban.service` drop-in setting `RuntimeDirectoryPreserve=yes` and reload systemd, so `/run/fail2ban` keeps its inode across a stop. Without it systemd recreates the directory on every restart, and the `fail2ban_ui` container's bind mount keeps the old, empty one and loses the control socket. The drop-in belongs to this role because it owns `fail2ban.service`.

#### Scenario: fail2ban restarted
- **GIVEN** the fail2ban UI container is running with `/var/run/fail2ban` bind-mounted
- **WHEN** fail2ban is restarted by a package upgrade or the `firewall` role
- **THEN** the container still reaches the new control socket without being recreated

### Requirement: The role owns jail.local
`jail.local` SHALL be authoritative from `fail2ban.jails`; any change written into it by other tools, including the fail2ban UI's Global Settings and per-jail `ignoreip`, SHALL be reverted by the next run of the role.

#### Scenario: UI change
- **WHEN** a Global Setting is changed in the fail2ban UI and `playbooks/fail2ban.yml` runs later
- **THEN** `jail.local` is restored to the templated content and the change is reported as drift until then

### Requirement: fail2ban running after every run
Every run of the role SHALL end with `fail2ban.service` enabled and active and answering `fail2ban-client ping`, and SHALL fail if it is not, so a fail2ban that died at start is never reported as a successful deploy.

#### Scenario: Service dead from an earlier run
- **GIVEN** fail2ban failed to start on a previous run and nothing in its configuration has changed since
- **WHEN** the role runs
- **THEN** fail2ban is started, or the run fails with the service's error
