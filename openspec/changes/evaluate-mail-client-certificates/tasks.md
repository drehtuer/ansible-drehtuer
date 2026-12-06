# Tasks

## 1. Decide

- [ ] 1.1 List every mail client in use (desktop, mobile, Nextcloud Mail) and check whether each can present a client certificate for IMAP, ManageSieve and SMTP submission
- [ ] 1.2 Check on the lab whether Postfix's Dovecot SASL client forwards the client certificate state, or whether submission needs Postfix-side `smtpd_tls_ask_ccert` / `check_ccert_access`
- [ ] 1.3 Choose the CA design (offline root, intermediate, CRL publication and renewal) and confirm it never reuses `imap.conf.ssl.ca`
- [ ] 1.4 Record the decision in this change's design.md: adopt (as second factor or as only factor) or reject, with the reason

## 2. Follow-up

- [ ] 2.1 On a yes, open the implementation changes (private CA; `imap` and `mail` spec deltas) and archive this one; on a no, record the reason and archive this one
