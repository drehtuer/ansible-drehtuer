# Tasks

## 1. Investigate

- [x] 1.1 Find out whether the notify_push daemon verifies against the system trust store or bundled roots, and how to add a CA if bundled: it uses the system trust store

## 2. Implement

- [x] 2.1 Change `cmd_seed_certs` in `.claude/skills/testlab/lab.sh` to generate a CA and a CA-signed leaf with the existing SAN list, and write the lineage files (`cert.pem`, `chain.pem`, `fullchain.pem`, `privkey.pem`)
- [x] 2.2 Install the CA in the guest's trust store (replacing any previous lab CA)
- [x] 2.3 Update the testlab skill docs, `doc/TESTING.adoc` and the testlab inventory comments that describe a self-signed certificate
- [x] 2.4 Run `invoke lint` (shellcheck covers `lab.sh`)

## 3. Verify

- [x] 3.1 On a freshly reset lab guest: `lab.sh seed-certs`, then `curl https://cloud.<lab domain>/` verifies without `-k`
- [x] 3.2 `playbooks/cloud.yml` completes on the guest, including `occ notify_push:setup`
- [x] 3.3 `playbooks/site.yml` completes unattended on the guest
