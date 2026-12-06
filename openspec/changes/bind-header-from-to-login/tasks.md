# Tasks

## 1. Decide

- [ ] 1.1 Choose the Lua rule or the multimap approach (design.md), after checking multimap selector joining and negative matching on the installed RSpamd

## 2. Implement

- [ ] 2.1 Render the ownership data for RSpamd from the same inventory as `/etc/sender_logins`, readable by `_rspamd`, sharing the alias-chain logic with `sender_logins.j2`
- [ ] 2.2 Add the rule and its symbol in `roles/spam`, firing only for authenticated mail whose header `From:` the login does not own
- [ ] 2.3 Add a reject entry for the symbol to `roles/spam/files/rspamd/force_actions.conf`
- [ ] 2.4 Update the `allow_username_mismatch` comment in `roles/spam/templates/rspamd/dkim_signing.conf.j2`
- [ ] 2.5 Extend the static/molecule tests for the new template; run `invoke lint` and `invoke test`

## 3. Verify on the lab, then production

- [ ] 3.1 On `yuggoth`: an authenticated account sending with its own header From on both domains is delivered and signed
- [ ] 3.2 Sending as an owned alias from Nextcloud Mail (envelope = account, header = alias) is delivered
- [ ] 3.3 Own envelope sender with `From:` another account's address, and a null envelope sender with a foreign header From, are both refused
- [ ] 3.4 Unauthenticated local mail (cron, Alertmanager) and Postfix bounces are unaffected
- [ ] 3.5 Deploy to `carcosa` and repeat 3.1–3.3
