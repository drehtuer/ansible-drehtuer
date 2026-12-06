# Automate the full-stack test

## Why

Static tests and molecule check a role in isolation, but the bugs that have cost the most here were interactions between roles: `iptables-restore` flushing fail2ban's chains, the `http` certificate bootstrap deadlocking against nginx, a certificate lineage name disagreeing with what three other roles read. The capability to catch them exists — a pristine QEMU/KVM guest per `vm.sh reset`, `site.yml` as the order, `lab.sh verify` asserting an end state (units, loopback binds, validators, packet filter, TLS) — and it is what found `sievec` compiled without `-c` and `fail2ban` starting before its logs exist. What is missing is running it without a person: today every full-stack run is started and read by hand.

## What Changes

- A single entry point (an `invoke` task, for example `invoke test-lab`) that resets the guest, seeds certificates, deploys through `site.yml` (see `openspec/changes/deploy-lab-through-site-playbook/`), runs `lab.sh verify`, and exits non-zero on any failure, with the log kept for reading.
- A schedule or trigger for it (see `design.md`), so it runs unattended — for example nightly, or on demand before a production deploy.
- Optionally, a rented Hetzner instance per run for what the local guest cannot show: real hardware, a real public address, and therefore a real certbot issuance.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: a full-stack test runs unattended against a pristine guest.

## Impact

- `tasks.py`, `.claude/skills/testlab/`, `doc/TESTING.adoc`; possibly a workflow.
- Depends on `openspec/changes/prove-site-playbook-end-to-end/` (a `site.yml` run that reaches the end on a lab guest, blocked by `openspec/changes/sign-lab-certificates-with-local-ca/`); until then the unattended run has a known failure at `cloud`.
- `group_vars/testlab/` holds vaulted values (`users.yml`, `cloud.yml`, `database.yml`, `backup.yml`, `wireguard.yml`, `valheim.yml`), so wherever it runs needs the vault password — which rules out CI as it stands.
