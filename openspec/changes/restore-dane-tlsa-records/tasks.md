# Tasks

## 1. Preconditions

- [ ] 1.1 Confirm `publish-dnssec-ds-records` is complete: both zones validate (`delv @1.1.1.1 drehtuer.net A`, `delv @1.1.1.1 drehtuer.de A`)

## 2. Key reuse and the mismatch check (roles/http)

- [ ] 2.1 Restore from `81a7123` (reverted in `58ec6f3`): `--reuse-key` on the certbot issuance command, the task setting `reuse_key = True` in the renewal configuration, the deploy hook's TLSA check and its `--verify` mode, and the read-only verify task
- [ ] 2.2 Deploy `playbooks/http.yml` to the lab, then to `carcosa`, and confirm `reuse_key = True` is in `/etc/letsencrypt/renewal/<cert_name>.conf`

## 3. TLSA records (roles/nsd inventory)

- [ ] 3.1 Compute the hash from the certificate currently served on port 25: `openssl x509 -in /etc/letsencrypt/live/<cert_name>/cert.pem -noout -pubkey | openssl pkey -pubin -outform DER | sha256sum`
- [ ] 3.2 Add `{name: _25._tcp.mail, type: TLSA, value: "3 1 1 <hash>"}` to both zones in `inventories/host_vars/carcosa/nsd.yml`, keeping every current record, and raise both zone serials
- [ ] 3.3 Run `invoke lint`, then `invoke run-playbook --playbook=playbooks/nsd.yml --hosts=carcosa`; the propagation check confirms all three secondaries carry the new serial

## 4. Verify

- [ ] 4.1 `dig +dnssec TLSA _25._tcp.mail.drehtuer.net @1.1.1.1` and the same for `drehtuer.de` return the record with the AD flag set
- [ ] 4.2 Run the deploy hook with `--verify` on `carcosa` and confirm it reports a match for every name on the certificate
- [ ] 4.3 Check both mail hosts with a DANE validator (for example `posttls-finger -c -l dane drehtuer.net` and `... drehtuer.de`, from a host with a validating resolver, reporting a `Verified` TLS connection)
- [ ] 4.4 After the next certificate renewal, re-run 4.2 and confirm the key and the pin still agree
- [ ] 4.5 Update the `http` spec with the key-reuse and mismatch-check requirement, and archive this change
