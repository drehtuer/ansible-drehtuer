# Restore the DANE TLSA records once the DS is live

## Why

DANE for SMTP (RFC 7672) lets a sending server verify the certificate on `mail.<domain>:25` from DNS instead of trusting whatever it is offered, closing the STARTTLS downgrade. It rides on DNSSEC: a TLSA record a resolver cannot validate is ignored. TLSA records were implemented, verified against the live certificate on port 25, and then reverted (commit `58ec6f3`, "Revert DANE, keep DNSSEC"), because without a DS they are inert while carrying a live liability: a certificate key change would break mail delivery the moment a DS did appear. MTA-STS (already deployed) covers the same downgrade attack in the meantime.

Blocked on `publish-dnssec-ds-records`. Do this after the DS is live, not before.

## What Changes

A revert of the revert (`git revert 58ec6f3`, original commit `81a7123`), adjusted to the current tree:

- `inventories/host_vars/carcosa/nsd.yml`: a TLSA record `_25._tcp.mail` with `3 1 1 <sha256 of the leaf certificate's SPKI>` (DANE-EE, SPKI, SHA-256) in both zones, and both zone serials raised. The hash in `81a7123` (`5c3352be...`) is stale: certbot has issued with fresh keys since `--reuse-key` was removed. **Recompute it from the certificate currently served**, after key reuse is back on, never take it from the old commit.
- `roles/http/tasks/main.yml` (capability `http`, owned elsewhere): `--reuse-key` on the issuance command, and a task setting `reuse_key = True` in `/etc/letsencrypt/renewal/<cert_name>.conf`, since the issuance task does not run on a host whose certificate already exists, plus a read-only task running the deploy hook with `--verify`.
- `roles/http/files/certbot-deploy-hook.sh` (capability `http`): the TLSA-versus-certificate mismatch check, run on every renewal and by hand as `--verify`, with names taken from the certificate's own SANs. It cannot fix the records (they live in the inventory) but makes a mismatch loud at the moment it happens.
- The DANE records live in the `nsd` zones; the `nsd` spec gains the requirement below.

The revert will not apply cleanly: the zone files and the http role have moved on (serials, DKIM selectors, `.de` names). Resolve by keeping every current record and re-adding only the DANE pieces.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `nsd`: adds the TLSA requirement for the mail host.
- `http` (owned by another capability author): key reuse across renewals and the TLSA mismatch check. No delta is written here; record the requirement in the `http` spec when this is applied.

## Impact

- `inventories/host_vars/carcosa/nsd.yml`, `roles/http/tasks/main.yml`, `roles/http/files/certbot-deploy-hook.sh`.
- Certificate keys stop rotating at renewal: one key is pinned until a deliberate rollover.
- From publication on, a certificate key change that is not preceded by a TLSA change makes DANE-validating senders refuse mail to both domains.
