# Tasks

## 1. Preconditions

- [ ] 1.1 Confirm the date is 2027-01-06 or later
- [ ] 1.2 Confirm `spam.dkim.sign` in `inventories/group_vars/all/spam.yml` is `[s202612r, s202612e]` and does not name `s202608`

## 2. Withdraw the DNS records

- [ ] 2.1 Delete the `s202608._domainkey` record from the `drehtuer.net` and the `drehtuer.de` zone in `inventories/host_vars/carcosa/nsd.yml`
- [ ] 2.2 Bump the `serial` of both zones
- [ ] 2.3 Run `invoke run-playbook nsd --hosts carcosa`
- [ ] 2.4 Verify all three secondaries serve the new serial and answer NXDOMAIN for `s202608._domainkey.drehtuer.net` and `s202608._domainkey.drehtuer.de`, while `s202612r` and `s202612e` still resolve for both domains

## 3. Retire the selector and keys

- [ ] 3.1 Remove `s202608` from `spam.dkim.selectors` and update the comment beside it
- [ ] 3.2 Run `invoke run-playbook spam --hosts carcosa`; expect no key generated and `rspamadm configtest` passing
- [ ] 3.3 On `carcosa`, delete `/var/lib/rspamd/dkim/*.s202608.key`, `*.s202608.txt`, `*.mail.key`, `*.mail.txt` and `drehtuer.net.mail.pub`
- [ ] 3.4 Send a message from each domain and confirm it still carries valid `s202612r` and `s202612e` signatures (`DKIM_SIGNED` in RSpamd's log, verification by a receiver)

## 4. Wrap up

- [ ] 4.1 Run `invoke lint`
