## Context

Mail logins are system accounts checked through PAM; Dovecot strips the domain (`auth_username_format = %n`), so the public address's local part is the login. `postfix-auth` (5 in 10 min) catches persistent sources, `postfix-auth-unknown-user` bans wrong names on the first failure, and nothing per-address can catch a botnet that tries the real name once or twice from each address.

## Goals / Non-Goals

**Goals:**
- Make SMTP-AUTH attempts under the publicly known name either impossible to reach or bannable on the first try.

**Non-Goals:**
- Lowering `postfix-auth`'s threshold: at under two attempts per address it would ban the owner before it banned the botnet.
- Changing IMAP's exposure on 993 (same login, but not the observed target).

## Decisions

Open. The options and what each implies:

| Option | Effect on the attack | Cost |
|---|---|---|
| Private login name (separate passdb) | Every real-name attempt becomes an unknown name, banned for 4 weeks on the first failure | A second credential store next to PAM; `sasl_usernames`, `sender_logins` and every client must use the new name |
| Renamed system account | Same | Touches the `users` role, home directory, Maildir paths, cron and file ownership |
| Submission via WireGuard only | Ends it: 587 unreachable from the internet | Every sending device needs the VPN; Nextcloud on the host is unaffected (loopback) |
| Accept | None | None; the password must stay strong |

## Risks / Trade-offs

- [Self-ban] -> a client still using the old name is banned for four weeks by `postfix-auth-unknown-user`; switch every client in one window, and know `fail2ban-client set postfix-auth-unknown-user unbanip <ip>`.
- [Drift between name lists] -> the login name has to appear in `sasl_usernames` and in the sender login map; derive both from one inventory value rather than listing them twice.
- [VPN dependency] -> with submission behind WireGuard, a broken tunnel stops outgoing mail from every device.

## Open Questions

- Which option, or accept?
- If a separate passdb: where its password hashes live (vaulted inventory) and how they are rotated.
