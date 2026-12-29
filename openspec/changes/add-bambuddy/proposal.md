# Proposal

## Why

The Bambu Lab A1 at home runs in LAN-only mode with Developer Mode, so Bambu Handy cannot reach it. Home Assistant shows and controls a running print but cannot upload a file or slice one. Bambuddy, a self-hosted web app, does both from a phone. The Raspberry Pi at home is too small for it (2 GB, about 400 MB available, Bambuddy idles at about 275 MB) and its slicer images are `linux/amd64` only. `carcosa` has the memory and the CPU, and WireGuard joins it to the home LAN.

## What Changes

- **New role `bambuddy`**, one Compose project on the system Docker with two containers, both pinned by tag and digest:
  - `ghcr.io/maziggy/bambuddy:1.4.1@sha256:0dae08ffdff5b22d5e602879d6e332dc0cec87d99991ed60a5060ce27aeb8a9a`, published on `127.0.0.1:8000` only, limited to 1 GB memory;
  - `ghcr.io/maziggy/orca-slicer-api:bambuddy-1.4.1@sha256:1d1ea91e976797ab656b0a688b793a81535f88046107b1b63b4781c8365b8c9b`, the slicer. It has no login, so it publishes no port and only Bambuddy reaches it, over an internal Docker network. Limited to 4 GB memory and 2 CPUs.
- **Reachable only through WireGuard.** nginx serves `bambuddy.<domain>` on the tunnel addresses, the pattern of `git` and `artifacts`. The phone is already a WireGuard peer, so it works at home and away.
- **Login before exposure.** The role creates the administrator through Bambuddy's setup API with a vaulted password, and writes the vhost only once Bambuddy reports the login as enabled.
- **Printer over the tunnel.** Bambuddy connects from `carcosa` to the printer's LAN address through the FRITZ!Box peer. Task 1.1 checks this before anything is built.
- **Name.** `bambuddy` is added to `http.letsencrypt.subdomains`, both zones in `nsd.zones` (raise both serials) and `dns.vpn.local_names`.
- **Backup.** Bambuddy's own scheduled backup files join `backup.paths`.

Verified on `yuggoth` first, except for the printer, which only `carcosa` can reach. No maintenance window. Order on production: `nsd`, `http` (certificate), `dns`, `bambuddy`, `backup`.

### Out of scope

- The Pi-hole records for `bambuddy.<domain>` (ansible-pihole). Home devices without WireGuard need them.
- Bambuddy's virtual printer and its Home Assistant integration. `ha-bambulab` on the Pi stays as it is.
- Signing in through Forgejo (OIDC).

## Capabilities

### New Capabilities

- `bambuddy`: the web app that uploads, slices and prints on the A1 at home: tunnel-only access, login, the private slicer, resource limits and state.

### Modified Capabilities

- `nsd`: "Both zones offer the same names" lists `bambuddy`. The delta is written against the text `add-artifact-keeper` leaves behind, so archive that change first.

## Impact

- New `roles/bambuddy` and `playbooks/bambuddy.yml`, imported by `playbooks/site-web.yml` after `artifact_keeper`.
- Inventory: a vaulted `bambuddy.yml` for production, throwaway values for testlab and `inventories/test`; `http.yml`, `nsd.yml`, `dns.yml` and `backup.yml` in their copies.
- `.github/renovate.json5`: both images in one group, and the `bambuddy-X.Y.Z` tag scheme.
- One new secret, the administrator's password, also kept in `carcosa.kdbx` (`secrets` spec).
- The printer's access code is entered in the web interface and stored in Bambuddy's database on `carcosa`.
- No new public port and no firewall rule.
