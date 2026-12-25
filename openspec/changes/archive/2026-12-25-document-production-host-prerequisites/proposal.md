# Document the production host prerequisites

## Why

The repository's goal is that the whole server can be rebuilt from scratch on a new host, but `doc/environment-setup.adoc` covers only the Dev Container. Nothing says what has to exist *before* Ansible can connect to a new production host, or what has to be arranged outside the host for it to serve anything.

## What Changes

A new section (or page, `doc/HOST-SETUP.adoc`) covering, in order:

- **Base OS** — Ubuntu 26.04 LTS server, amd64; the provider image used today (Hetzner's install image) and what it leaves behind that the roles correct (for example the image name in `/etc/hosts`, which `roles/system` rewrites).
- **Disk layout** — partitioning and filesystems the roles and the backup assume (backup repository location, space for Nextcloud data and the restic repository).
- **Bootstrap access** — how the first connection is made before the `users` and `sshd` roles have run: the initial account and key, `ansible_user` in `host_vars/<host>/connection.yml` (vaulted), the order `users` then `sshd` (which locks root login and password authentication), pre-generating host keys with `roles/sshd/scripts/generate_keys.sh <host>`, and a second session held open.
- **Network** — the public IPv4 and IPv6 addresses recorded as `ip_v4`/`ip_v6` in `inventories/machines.yml`, reverse DNS (PTR) for mail, any provider firewall in front of the host.
- **DNS delegation** — registering both domains' NS records at the registrar to the secondaries, configuring the secondaries to pull from this host as a hidden primary with the per-zone TSIG keys, glue where needed, and the DS records once DNSSEC is on. The ordering constraint is that the zone must be deployed with `playbooks/nsd.yml` before the secondaries are pointed at it (see `openspec/specs/nsd/spec.md`), and every certificate name must resolve before `playbooks/http.yml` runs (see `openspec/specs/served-domains/spec.md`).
- **Outside accounts** — Let's Encrypt (email in `http.letsencrypt.email`), Ubuntu Pro token, Spamhaus DQS key, and anything else a role needs a credential for, each pointing at its vaulted variable.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `documentation`: the documentation covers the target host's prerequisites.

## Impact

- New `doc/HOST-SETUP.adoc` (or a section in `doc/environment-setup.adoc`), `tasks.py` `antora_nav`, `README.adoc`.
- Overlaps with the "restore a host from scratch" and "add a host" runbook procedures (`openspec/changes/write-day-2-runbook/`); this page is the prerequisites, the runbook links it.
