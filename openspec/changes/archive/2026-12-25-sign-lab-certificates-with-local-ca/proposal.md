# Sign lab certificates with a local CA so Client Push can self-test

## Why

`occ notify_push:setup` cannot succeed on a lab guest, and because `roles/cloud` fails the run when that self-test fails, `playbooks/cloud.yml` fails outright there, which stops `playbooks/site.yml` from finishing unattended on the lab. The guest's name resolution was the first cause and is fixed (`system.extra_names`). The remaining cause is the certificate: `lab.sh seed-certs` installs a *self-signed* leaf, and the push daemon verifies TLS with rustls, which rejects a CA certificate used as an end entity: `invalid peer certificate: Other(OtherError(CaUsedAsEndEntity))`. `notify_push:setup` then reports the 500 that comes back from its self-test.

This is a lab-tooling limit, not a role fault: `carcosa` serves a real Let's Encrypt certificate and the daemon verifies it.

## What Changes

- `cmd_seed_certs` in `.claude/skills/testlab/lab.sh` generates a small throwaway CA and a leaf certificate signed by it (same SAN list as today, derived with the expression copied from `roles/http`), instead of a self-signed leaf.
- The CA certificate is installed in the guest's system trust store, so nginx clients on the guest (the push daemon, `curl`, Nextcloud itself) verify the leaf.
- `fullchain.pem` holds leaf + CA, `chain.pem` the CA, `cert.pem` the leaf, `privkey.pem` the leaf key, matching the Let's Encrypt lineage layout the `http` role reads.
- No change to `roles/cloud`: the self-test stays strict.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This changes lab tooling, not a configured-host capability; the lab workflow is described by the testlab skill.

## Impact

- `.claude/skills/testlab/lab.sh` (`seed-certs`), possibly `.claude/skills/testlab/SKILL.md` and `doc/TESTING.adoc` where they describe the seeded certificate, and the comments in `inventories/group_vars/testlab/http.yml` / `identity.yml` that say the certificate is self-signed.
- Any fake private key involved is generated on the guest and never committed.
