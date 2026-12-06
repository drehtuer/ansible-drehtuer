# Evaluate client certificates for IMAP and SMTP authentication

## Why

SMTP submission and IMAP authenticate with passwords only; client certificates were never considered. Both already go through one place: Postfix delegates SASL to Dovecot (`smtpd_sasl_type = dovecot`, `smtpd_sasl_path = private/auth` in `roles/mail/templates/postfix/main.cf.j2`), and Dovecot authenticates against system accounts (`passdb pam`, `userdb passwd`, `auth_mechanisms = plain login` in `roles/imap/templates/dovecot-2.4.conf.j2`). That makes the Dovecot side of a move smaller than it looks. The real cost is elsewhere, and the decision whether to do it at all is still open.

## What Changes

This change is the decision, not the implementation. It produces a recorded yes/no, and on a yes, the follow-up changes to build it.

- Settle whether certificate authentication is worth its cost here (see design.md): a private CA with issuance, renewal and revocation; uneven client support, especially on mobile; and, if certificates replace passwords rather than adding to them, no fallback - a lost device is a lockout rather than a password reset.
- Settle the CA. **The trap is the CA.** `imap.conf.ssl.ca` points at Let's Encrypt's chain (`/etc/letsencrypt/live/<fqdn>/chain.pem`), because serving the certificate needs it; reusing it to *validate* clients would make every certificate Let's Encrypt has ever issued authenticate as a local user. Client validation needs a private CA of its own. The Dovecot 2.3 template already renders that chain as `ssl_ca`, which in 2.3 is exactly the client-validation CA - harmless only while `ssl_verify_client_cert` stays off.
- Confirm whether SMTP really follows Dovecot. The Dovecot settings (`auth_ssl_require_client_cert`, `auth_ssl_username_from_cert`, plus `ssl_server_ca_file` / `ssl_server_request_client_cert` / `ssl_server_cert_username_field` on 2.4) act on Dovecot's own TLS sessions. Whether Postfix's Dovecot SASL client passes the client-certificate state over `private/auth` has to be checked; if not, submission needs Postfix's own `smtpd_tls_ask_ccert` and a certificate check in `mua_*` restrictions.

## Capabilities

### New Capabilities

None

### Modified Capabilities

None until the decision is made. A yes would modify `imap` (authentication requirements), `mail` (submission) and add a capability for the private CA.

## Impact

- Code: none in this change. A yes touches `roles/imap/templates/dovecot-2.4.conf.j2` (and 2.3 while it exists), `roles/imap/defaults/main.yml` (a separate client-CA path, never `imap.conf.ssl.ca`), `roles/mail` for submission, and a new place to run the CA.
- Interacts with `stop-real-username-smtp-auth-guessing`: certificates-only submission would also end password guessing on the real username.
- Verification of a yes would be on the lab first (`testlab_vm`), then `carcosa`; switching authentication on `carcosa` needs every mail client (including Nextcloud Mail, which logs in to IMAP and ManageSieve over loopback) re-provisioned in the same window.
