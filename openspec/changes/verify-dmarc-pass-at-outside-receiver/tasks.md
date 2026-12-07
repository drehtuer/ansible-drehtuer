# Tasks

## 1. Send test messages

- [ ] 1.1 From a client authenticated on port 587, send a message with `From:` on `drehtuer.net` to an outside receiver (a large provider's mailbox and/or `check-auth@verifier.port25.com`)
- [ ] 1.2 Send the same with `From:` on `drehtuer.de`

## 2. Read the results

- [ ] 2.1 For each received copy, record the `Authentication-Results` (or the checker report): SPF result and domain, each DKIM signature's result and selector (`s202612r`, `s202612e`), and the DMARC result
- [ ] 2.2 Confirm `dmarc=pass` for both domains; note whether the receiver verified the Ed25519 signature, the RSA one, or both
- [ ] 2.3 If anything other than pass appears, open a change for the cause before archiving this one
