# Tasks

## 1. Decide

- [ ] 1.1 Count SASL failures on `carcosa` over a fortnight, split into real name and unknown names, as the baseline
- [ ] 1.2 Choose: private login name, renamed account, submission via WireGuard only, or accept; record the choice and reason in design.md

## 2. Implement (unless accepted)

- [ ] 2.1 Write the spec deltas for the chosen option (`imap` and `fail2ban` for a login name; `firewall`, `mail`, `wireguard` for VPN-only submission) and implement them
- [ ] 2.2 Keep `fail2ban.sasl_usernames` and the sender login map derived from the same source as the new login name
- [ ] 2.3 `invoke lint` and `invoke test-static`

## 3. Verify

- [ ] 3.1 Deploy to `testlab_vm`; confirm the owner can log in, send from their own address on both domains, and that a failure under the public local part is banned on the first try (or that 587 is unreachable off-tunnel)
- [ ] 3.2 Reconfigure every client, deploy to `production`, and repeat the checks on `carcosa`
- [ ] 3.3 After a fortnight, compare SASL failures under the real name with the baseline from 1.1
