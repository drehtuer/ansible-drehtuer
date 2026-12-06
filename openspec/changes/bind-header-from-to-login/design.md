# Design: header From ownership for authenticated mail

## Context

Postfix enforces envelope-sender ownership on port 587 with `smtpd_sender_login_maps = hash:/etc/sender_logins` (format `<address> <login>[, <login>...]`, rendered by `roles/mail/templates/postfix/sender_logins.j2`). Dovecot's `auth_username_format = %n` means the login Postfix and RSpamd see is always the bare account name. RSpamd signs authenticated mail for any served domain as long as the header domain matches the envelope domain. Nothing compares the header local part with the login.

## Goals / Non-Goals

**Goals:**
- Refuse authenticated mail whose header `From:` address the login does not own.
- One source of truth for ownership: the inventory, rendered by Ansible.
- Keep the alias case working: envelope = account, header = an alias the account owns.

**Non-Goals:**
- Checking unauthenticated mail; inbound mail on port 25 is DMARC's job.
- Checking `Sender:` or `Reply-To:`.
- Changing the Postfix envelope check.

## Decisions

Open — choose one before implementing:

1. **Lua rule reading an ownership map.** Render the same ownership data to a file RSpamd can read (e.g. under `/etc/rspamd/local.d/maps.d/`, readable by `_rspamd`), load it as an RSpamd map, and register a symbol in `rspamd.local.lua` that fires when `task:get_user()` is set and the lowercased header From address does not list that user. Most direct; adds the repo's first Lua.
2. **`multimap` keyed on login and From.** Render the map a second time as `<login>:<address>` pairs and use a `selector`-type multimap that joins the authenticated user and the MIME From address, firing on a *miss*. No Lua, but negative matching and selector joining in multimap need to be confirmed against the installed RSpamd version first.

Either way the symbol is wired into `force_actions.conf` as a reject with a clear message, like `SPF_FAILED_REJECT`.

The ownership walk (alias chains) should be computed once; consider moving it into a variable or filter shared by the Postfix and RSpamd templates rather than duplicating the Jinja loop.

## Risks / Trade-offs

- A wrong or missing map rejects all submitted mail → test on the lab first, and make the rule fail open (no symbol) if the map cannot be loaded, matching `milter_default_action = accept`.
- Header From with several addresses, or display-name tricks → decide: refuse unless every address is owned.
- Null envelope sender with a forged header From is exactly the case to catch; it must not be exempted.

## Open Questions

- Lua rule or multimap?
- Should a match on a foreign domain (not served) in an authenticated header From be refused too? The envelope check already refuses foreign envelope senders.
