## Context

Mail authentication today: Dovecot checks passwords through PAM for IMAP (993) and ManageSieve (4190), and answers Postfix's SASL requests for submission (587) over `/var/spool/postfix/private/auth`. Accounts are system users; `auth_username_format` strips the domain. The TLS certificate is a public Let's Encrypt certificate, and `imap.conf.ssl.ca` names Let's Encrypt's intermediate chain for serving it.

## Goals / Non-Goals

**Goals:**
- Decide whether client certificates should authenticate mail clients, in addition to or instead of passwords.
- If yes, fix the CA design before any Dovecot setting is changed.

**Non-Goals:**
- Changing the public server certificate or its CA.
- Client certificates for any non-mail service.

## Decisions

- **Never validate clients against `imap.conf.ssl.ca`.** That file is Let's Encrypt's chain; trusting it for client authentication would accept any Let's Encrypt certificate whose name maps to a local user. A client-CA variable of its own is required, pointing at a private CA used for nothing else.
- **Private CA, offline root.** Options to weigh: a small offline root with a short-lived intermediate on the host (e.g. `step-ca` or plain `openssl ca`), or a single offline CA that signs client certificates by hand. Either needs a CRL or OCSP that Dovecot checks (`ssl_require_crl` defaults on in 2.3, `ssl_server_require_crl` on 2.4), so a revocation list must be published and renewed or every login fails.
- **Additive before exclusive.** If adopted, start with certificates required *in addition* to passwords (`auth_ssl_require_client_cert` with the existing passdb), not certificate-only, so a lost or expired certificate is fixed by issuing a new one, not by a lockout plus SSH access.

## Risks / Trade-offs

- [CA operations are the real cost] -> issuance, renewal before expiry, revocation and CRL publication all become recurring work; monitoring would need an expiry alert for the CRL and the client certificates.
- [Mobile clients] -> client-certificate support in mail apps is uneven, especially on Android and iOS; check every client in use before committing.
- [No fallback when certificate-only] -> a lost device means no mail access until a new certificate is issued from the offline CA.
- [Nextcloud Mail] -> it connects to IMAP and ManageSieve as an ordinary client over loopback; it would need a certificate of its own or an exemption, and an exemption by source address undoes part of the point.
- [SMTP may not follow] -> if Postfix does not forward client-certificate state to Dovecot SASL, submission needs its own Postfix-side check, which is a second place to configure the CA.

## Open Questions

- Certificates as a second factor, or as the only factor?
- Which clients must keep working, and do they all support client certificates?
- Does Postfix's Dovecot SASL client forward the TLS client certificate state, or does submission need `smtpd_tls_ask_ccert` and `check_ccert_access`?
