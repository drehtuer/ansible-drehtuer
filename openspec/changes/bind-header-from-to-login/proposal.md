# Bind the header From: of submitted mail to the login

## Why

The envelope half is closed: on the submission port `reject_authenticated_sender_login_mismatch` runs ahead of the permits against `/etc/sender_logins`, so a login can only use an envelope sender it owns. Postfix never looks at the header `From:`, though, and RSpamd only compares the header *domain* with the envelope's (`allow_hdrfrom_mismatch = false`; `allow_username_mismatch = true` because logins are bare names). So a stolen password can still send `MAIL FROM:<drehtuer@drehtuer.net>` with `From: anyone@drehtuer.net`, or with a null envelope sender, and RSpamd DKIM-signs it — a correctly signed forgery of any address at a served domain.

## What Changes

- RSpamd checks, for authenticated mail only, that the header `From:` address is owned by the SASL login, using the same ownership as `/etc/sender_logins` (each account owns its own address on every served domain; each alias belongs to every account its forwards lead to, following chains), and refuses a mismatch through `force_actions`.
- The ownership data is rendered by Ansible from the same inventory (`users.users`, `mail.aliases`, `[domain] + domain_aliases`) so it cannot drift from the Postfix map. Two implementation options are open, see design.md: a small Lua rule reading the ownership map, or rendering the map a second time for a `multimap` rule keyed on login and From.
- Unauthenticated mail (port 25, local services on 127.0.0.1 without a login, Postfix's own bounces) is not affected.
- Must keep working: a client (Nextcloud Mail) that sets the envelope sender to the account but the header `From:` to an alias the account owns.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spam`: adds a requirement that authenticated mail may only carry a header `From:` owned by its login.

## Impact

- `roles/spam` (new rule and `force_actions.conf` entry, possibly a rendered map), possibly `roles/mail` if the ownership map template is shared; inventory unchanged.
- `/etc/sender_logins` is `0640 root:postfix` and RSpamd runs as `_rspamd`, so RSpamd cannot read it as is; a second rendering with its own ownership is needed either way.
- `roles/spam/templates/rspamd/dkim_signing.conf.j2` carries a comment pointing at this change from `allow_username_mismatch`; update it when done.
- Tests: the molecule/static render tests for `spam`, and a lab run (`yuggoth`) before production.
