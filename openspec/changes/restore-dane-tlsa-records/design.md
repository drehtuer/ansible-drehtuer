# Design: restoring DANE

## Context

The previous implementation (`81a7123`) published `3 1 1` TLSA records at `_25._tcp.mail.<zone>` in both zones, pinned the certificate key with certbot's `--reuse-key` plus `reuse_key = True` in the renewal configuration, and had the deploy hook compare the published TLSA against the certificate on every renewal. It was reverted in `58ec6f3` because no DS could be published. Since then certbot has issued with fresh keys, so the old hash no longer matches.

## Goals / Non-Goals

**Goals:**
- DANE-validating senders verify the certificate on `mail.drehtuer.net:25` and `mail.drehtuer.de:25`.
- A key change that would break the pin is detected at renewal and at deploy time.

**Non-Goals:**
- DANE for other ports or services (HTTPS, IMAP, submission).

## Decisions

- **DANE-EE, SPKI, SHA-256 (`3 1 1`).** Pins the leaf key rather than a CA, so Let's Encrypt changing intermediates does not matter, and the record survives renewals as long as the key is reused.
- **Key reuse before publication.** Turn key reuse on and let it reach the renewal configuration first, then compute the hash from the key that will be reused, then publish. Publishing first would pin a key the next renewal throws away.
- **Check, do not assume.** Key reuse is a convention (a recreated lineage, a forced renewal without reuse, or a lost `reuse_key` line all change the key), so the deploy hook's mismatch check comes back with the records.

## Risks / Trade-offs

- [Certificate key changes while the TLSA still pins the old one] → DANE-validating senders refuse mail → the deploy-hook check makes it loud at renewal; recovery is publishing the new hash and waiting for the secondaries to transfer.
- [One key used indefinitely] → a longer-lived private key → accepted trade for a stable pin; a deliberate rollover is the way out.

## Open Questions

- Key rollover procedure: the old implementation pinned one key indefinitely. Whether to plan rollovers by publishing the next key's TLSA beside the current one before switching is undecided.
