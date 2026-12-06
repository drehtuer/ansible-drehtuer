# Tasks

## 1. Implement

- [ ] 1.1 Make `roles/cloud` remove `/tmp/{{ cloud_archive }}` after the upgrade block (or in its `always` section), keeping the removal after the fresh-install extract
- [ ] 1.2 Run `invoke lint`

## 2. Verify

A lab guest cannot finish `playbooks/cloud.yml` until `sign-lab-certificates-with-local-ca` is done (the `notify_push:setup` self-test fails there); until then verify 2.1 on the guest and 2.2 on `carcosa`.

- [ ] 2.1 On a lab guest, install the previous release, bump the pin, run `playbooks/cloud.yml`: the archive is gone from `/tmp` afterwards
- [ ] 2.2 Run the playbook again on that guest: `changed=0`
- [ ] 2.3 Confirm on `carcosa` at the next real upgrade that the run after it reports no change
