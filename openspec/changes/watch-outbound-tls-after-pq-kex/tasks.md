# Tasks

## 1. Watch

- [ ] 1.1 Weekly, grep `/var/log/mail.log` on `carcosa` for outbound `postfix/smtp` TLS failures and handshake errors, and note the negotiated groups in `TLS connection established to` lines
- [ ] 1.2 Read any TLS-RPT reports received at `postmaster@` for failures
- [ ] 1.3 For any failure, confirm the message was retried without TLS and delivered rather than bounced, and record the peer

## 2. Close

- [ ] 2.1 After a few weeks with nothing to report, archive this change
- [ ] 2.2 If a peer fails reproducibly, open a change against `post-quantum-key-exchange` instead
