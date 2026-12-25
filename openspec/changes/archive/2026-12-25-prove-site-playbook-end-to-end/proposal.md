# Prove site.yml end to end on a pristine guest

## Why

A from-scratch provision is one command: `vm.sh reset`, `lab.sh seed-certs`, `invoke run-playbook --playbook=playbooks/site.yml --hosts=yuggoth`. A run against a guest reset to a pristine image carried it through the base system, the platform services, nginx and Nextcloud, then stopped at `occ notify_push:setup` in `playbooks/cloud.yml`; the remaining stages, run individually, all reported `failed=0`. So the order is proven, but a single unattended run has never reached the end, and it cannot until that step succeeds on a lab guest. That single run is what the repository's rebuild-from-scratch goal actually asks for, and it has to happen on Ubuntu 26.04, the release production runs.

## What Changes

Nothing in `site.yml` itself. The work is to unblock and then perform the run:

- `notify_push:setup` fails on a lab guest because the push daemon verifies TLS with rustls, which rejects `lab.sh seed-certs`' self-signed certificate (`invalid peer certificate: Other(OtherError(CaUsedAsEndEntity))`). The fix is `openspec/changes/sign-lab-certificates-with-local-ca/`.
- On a 26.04 guest the push daemon has also failed with `Unhandled rejection: Redis(Incompatible type - "Response type not string compatible." (value was nil))`. Either a second cause behind the same step or something new on 26.04; investigate once the certificate cause is gone.
- Then run `site.yml` once, unattended, on a pristine 26.04 guest.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. The behavior is the `Staged umbrella playbook` requirement of `openspec/specs/host-build/spec.md`; this change verifies it.

## Impact

- Depends on `sign-lab-certificates-with-local-ca` and on `move-testlab-vms-to-ubuntu-2604` (or `LAB_VM_RELEASE=26.04`).
- Unblocks `automate-full-stack-testing`.
