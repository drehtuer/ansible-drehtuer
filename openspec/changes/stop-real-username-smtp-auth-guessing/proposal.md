# Stop SMTP-AUTH guessing under the real username

## Why

About two thirds of the SMTP-AUTH brute force against `carcosa` uses the one valid username, and fail2ban cannot reach it. `postfix-auth-unknown-user` bans any address on its first failure under a name no account has (roughly a third of the attempts). The rest arrive under the real name from well over a thousand addresses at under two tries each, below any per-address threshold that would not also ban the owner for a few typos. Attackers know the name because it is the local part of the public mail address, and Dovecot's `auth_username_format = %n` makes the local part the login.

With no successful logins and a strong password this is noise rather than risk, so this change is a choice, not a fix for a fault. It may legitimately end with "accept".

## What Changes

Decide between, and then implement one of:

- **A login name that is not the address.** Dovecot's `passdb` is PAM on system accounts today, so this means either a separate mail passdb (e.g. a `passwd-file` passdb/userdb mapping a private login name to the system account) or renaming the account. Afterwards every attempt under the public local part is a wrong name, and `postfix-auth-unknown-user` bans it on the first try. `fail2ban.sasl_usernames` (derived from the `users` role today) must then list the new login names instead, or the owner gets banned on login.
- **Submission only through WireGuard.** Close 587 in `firewall.rules.tcp` and reach submission over the tunnel. This ends the attack outright but puts every sending device on the VPN; port 25 stays open for inbound mail and offers no AUTH.
- **Accept** the noise and record it.

## Capabilities

### New Capabilities

None

### Modified Capabilities

None in this change. The first option would modify `imap` (authentication and username mapping) and `fail2ban` (`sasl_usernames`); the second would modify `firewall`, `mail` and `wireguard`.

## Impact

- `roles/imap/templates/dovecot-2.4.conf.j2` (passdb/userdb, `auth_username_format`), `roles/fail2ban/defaults/main.yml` (`sasl_usernames`), possibly `roles/users`; or `inventories/group_vars/all/firewall.yml` and the WireGuard peers.
- Every mail client, Nextcloud Mail included, must be reconfigured in the same window as the switch, or it locks itself out and, for the first option, gets its address banned for four weeks.
- `smtpd_sender_login_maps` (`/etc/sender_logins`, `roles/mail`) keys on the bare login; a new login name must be mapped there too, or the owner cannot send from their own address.
- Verified on the lab first, then on `carcosa`, by counting SASL failures under the real name in the journal before and after.
- Related: `evaluate-mail-client-certificates` would also end password guessing if submission became certificate-only.
