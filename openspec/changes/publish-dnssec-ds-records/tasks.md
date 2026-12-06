# Tasks

## 1. Pre-checks

- [ ] 1.1 Confirm `find-registrar-route-for-ds` has produced a working way to submit a DS
- [ ] 1.2 Run `invoke run-playbook --playbook=playbooks/nsd.yml --hosts=carcosa` and confirm it is green, including the signature-expiry check
- [ ] 1.3 Confirm `nsd-resign.timer` is enabled and has a next run scheduled (`systemctl list-timers nsd-resign.timer`)
- [ ] 1.4 For each zone and each of this host and the three secondaries, confirm the DNSKEY set is served with the KSK key tag (43736 for `drehtuer.net`, 51108 for `drehtuer.de`): `dig +multi DNSKEY <zone> @<server>`, which prints each key tag
- [ ] 1.5 Recompute the DS from the served DNSKEY (`dig DNSKEY <zone> @ns1.first-ns.de | dnssec-dsfromkey -2 -f - <zone>`) and confirm it equals the record in the proposal

## 2. Publish drehtuer.net

- [ ] 2.1 Submit `drehtuer.net. IN DS 43736 13 2 A2063E2191F71BD3F561C1D21E525F5291BCE400C5776A2670C470B23A11E5DD`
- [ ] 2.2 Confirm the parent serves it: `dig DS drehtuer.net @a.gtld-servers.net`
- [ ] 2.3 Verify `delv @1.1.1.1 drehtuer.net A` reports a fully validated answer, and `dig +dnssec drehtuer.net A @1.1.1.1` has the AD flag set
- [ ] 2.4 Verify mail and web still work for `drehtuer.net` (an inbound test message, an HTTPS request)

## 3. Publish drehtuer.de

- [ ] 3.1 Submit `drehtuer.de.  IN DS 51108 13 2 8EB48A3A121749C1E543CE9DE7EB46B59B49A409387D265594BEC0EBD3A09FA0`
- [ ] 3.2 Confirm the parent serves it: `dig DS drehtuer.de @a.nic.de`
- [ ] 3.3 Verify `delv @1.1.1.1 drehtuer.de A` reports a fully validated answer, and the AD flag is set
- [ ] 3.4 Verify mail and web still work for `drehtuer.de`

## 4. Close

- [ ] 4.1 After the next scheduled re-signing, re-run 2.3 and 3.3 and confirm the `nsd` playbook's expiry check still passes
- [ ] 4.2 Archive this change so the `nsd` spec records that the chain of trust is published
