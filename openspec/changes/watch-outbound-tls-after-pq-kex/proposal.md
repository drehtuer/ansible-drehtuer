# Watch outbound mail for TLS failures after the post-quantum key exchange

## Why

Since 2026-12-06 Postfix on `carcosa` offers a key share for `X25519MLKEM768` first when sending (`tls_eecdh_auto_curves`, part of the `post-quantum-key-exchange` capability). A receiving server without it should just ask for X25519 at the cost of one round trip, but a broken TLS stack or middlebox could choke on the larger ClientHello instead. Nothing has been seen to fail yet; this is the watch period.

## What Changes

- Read outbound TLS results in `/var/log/mail.log` (`smtp_tls_loglevel = 1`): `TLS connection established to` lines, and any TLS handshake failures, `lost connection ... during TLS`, or deliveries that fell back to cleartext for a peer that offers STARTTLS.
- Read the TLS-RPT reports that arrive at `postmaster@<domain>` (gzipped JSON, `application/tlsrpt+gzip`); note they cover *inbound* sessions to this host, which use the same group list.
- At `smtp_tls_security_level = may`, Postfix should retry such a delivery without TLS rather than bounce it; confirm that is what happens if a failure appears.
- If a peer fails reproducibly, the fix belongs to the `post-quantum-key-exchange` capability (e.g. a per-destination TLS policy), not here.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. Watch item; outbound TLS behavior is specified in `mail` ("Outbound TLS is opportunistic") and the group list in `post-quantum-key-exchange`.

## Impact

- No code change expected. Archive after a few weeks with nothing to report.
