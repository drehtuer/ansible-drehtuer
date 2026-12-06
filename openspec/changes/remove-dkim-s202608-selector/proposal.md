# Remove the superseded s202608 DKIM selector

## Why

Outbound mail is signed with `s202612r` (RSA-4096) and `s202612e` (Ed25519) since 2026-12-06, verified against live DNS. The RSA-2048 `s202608` records stay published only so that mail signed before the switch still verifies. A month is far longer than any message stays in flight, so once it has passed the old records, the old selector and the unused private keys are dead weight. Not before 2027-01-06.

## What Changes

- Delete `s202608._domainkey` from both zones in `nsd.zones` (`inventories/host_vars/carcosa/nsd.yml`, owned by the `nsd` capability), bump both zone serials, and run `playbooks/nsd.yml`.
- Drop `{selector: s202608, type: rsa, bits: 2048}` from `spam.dkim.selectors` in `inventories/group_vars/all/spam.yml`, and update the comment there that says s202608 stays while its record is published.
- Remove the unused private keys on the host by hand, since the role never deletes a key: `/var/lib/rspamd/dkim/*.s202608.key` (and their `.txt`), `*.mail.key` (and their `.txt`) from the selector before that, and `drehtuer.net.mail.pub`.
- Ordering: the DNS removal and the `selectors` edit are independent of signing, because `spam.dkim.sign` no longer names `s202608`. Do not touch `s202612r`/`s202612e`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. The rotation requirement of `spam` already says superseded selectors stay published until their mail is no longer in flight; this change is that rule's last step, not a change to it.

## Impact

- `inventories/host_vars/carcosa/nsd.yml` (both zones, serials), `inventories/group_vars/all/spam.yml`.
- On `carcosa`: files under `/var/lib/rspamd/dkim/`.
- The role's assertion that every `sign` selector is in `selectors` still holds, since `sign` is `[s202612r, s202612e]`.
