# Automate enabling Sieve on Nextcloud Mail accounts

## Why

The server half of mail filtering is fully automated: `roles/imap` opens the ManageSieve listener and `roles/cloud` installs the Mail app, whose *Filters* screen is the only Sieve editor available from a phone (no Android mail client speaks ManageSieve). The last step is not automated: every user still has to switch Sieve on in Mail's own account settings by hand. This is upstream's limit, not a shortcut taken here, so the work is to watch for a supported API and adopt it once it exists.

## What Changes

- Nothing until upstream exposes Sieve settings to `occ` (or an equivalent supported, scriptable API). Today `occ mail:account:create` and `mail:account:update` have no Sieve options, and provisioning configs, which do carry `sieveEnabled`/`sieveHost`/`sievePort`, are reachable only through the admin UI (nextcloud/mail#10356).
- Once such an API exists: have `roles/cloud` enable Sieve on Mail accounts with host = the host's public mail name (the one on the certificate, e.g. `mail.drehtuer.net`, never `127.0.0.1`), port = `imap.managesieve.port` (4190), STARTTLS, and the same credentials as IMAP.
- Deliberately NOT done: writing `oc_mail_accounts` directly. It would work, and the same move was made once to correct `classification_enabled`, but that corrected existing data rather than standing in for a supported API. An account is created by its user, not by a playbook, so the role should not reach into that table.

Until then the manual step per user is: Mail → account settings → Sieve: enable, host = public mail name, port 4190, STARTTLS, IMAP username and password. One editor per account: Mail can view but not save back a script another ManageSieve client created.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None yet. When the supported API exists, the change gains a delta on `cloud` describing the automated Sieve setup; the ManageSieve listener itself belongs to the `imap` capability.

## Impact

- `roles/cloud` (future task, `cloud` inventory if the values become variables).
- Lab testing caveat: lab names resolve to private addresses, which Nextcloud refuses as remote servers unless `allow_local_remote_servers` is set. Proving Mail's end of the connection on a test guest needs that switched on for the test only; production must not set it (see the `cloud` spec).
