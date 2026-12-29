# Design

## Context

- The FRITZ!Box is the WireGuard peer `M_HvP`; its `networks` route the home LAN from `carcosa`. That LAN clients reach `carcosa` this way is in daily use (`git`, `artifacts`). The other direction, `carcosa` opening connections to a LAN device, is not verified.
- To the printer Bambuddy needs MQTT over TLS (8883), FTPS (990, plus passive data ports) and port 6000 for the A1's camera. The printer needs an SD card.
- A new Bambuddy has no login and answers its API to anyone. `POST /api/v1/auth/setup` creates the administrator once; afterwards the API answers 401 without a login and the setup answers 403. Checked with 1.4.1.
- `carcosa` has 64 GB and 8 threads. The CI runners may take 40 GB (`inventories/group_vars/production/forgejo_runner.yml`).

## Goals / Non-Goals

**Goals:** start a print from a phone; nothing of it visible from the internet; no effect on mail, Nextcloud or DNS.

**Non-Goals:** printing while the tunnel is down. A print that has started runs from the SD card and does not need the tunnel.

## Decisions

**One Compose project, two networks.** Bambuddy is on `default` (to reach the printer) and on `slicer`; the slicer is only on `slicer`, which is `internal: true`. The slicer then has no published port, no vhost and no way out, and Bambuddy calls it as `http://orca-slicer-api:3000` (`SLICER_API_URL`). That variable is enough, without an address in the UI. An earlier draft put Bambuddy on the Pi and the slicer behind an nginx allow-list; all of that falls away.

**Bridge network, not host networking.** Bambuddy's address can be set (`HOST`), so host networking on loopback would work. On a bridge, though, the app cannot reach Redis, PostgreSQL or Grafana on the host's loopback. The bridge loses only printer discovery, which does not cross the tunnel anyway: the printer is added by address.

**Login through the API, vhost last.** The role starts the container, waits for `/health`, sends the setup request to `127.0.0.1:8000` if `/api/v1/auth/status` says `requires_setup`, asserts `auth_enabled`, and only then writes the vhost. The password must satisfy Bambuddy's rules (8 characters, upper and lower case, digit, special character); the role checks them first, because the request's own error is hidden. The task is `no_log`. A later password change in the UI is left alone.

**Slicing is switched on in the UI, with two settings.** _Preferred Slicer_ has to be changed to OrcaSlicer: Bambuddy starts out with Bambu Studio and then calls that one's address, where nothing answers (502). _Use Slicer API_ decides what the _Slice_ button does. The role leaves both alone, like every other UI setting.

**User and capabilities.** Bambuddy runs as a system account of its own, `bambuddy`, through `user:`. Not as the image's default uid 1000: that is a person's login on the host, which could then read the data directory. It has `cap_drop: ALL`, `cap_add: NET_BIND_SERVICE` and `no-new-privileges`. The capability looks unnecessary, since no low port is used, but the image sets it on the Python binary, and without it the start fails with "Operation not permitted" (exit code 126). The slicer runs as root in its image; it gets `cap_drop: ALL` and `no-new-privileges`, and task 1.2 showed that this is enough. Its image lacks the directory `/app/data`, and without it `/health` answers 503 and the container counts as unhealthy, whatever the capabilities. Bambuddy stores nothing there, so it is a small `tmpfs`; models are sliced in `/tmp`.

**OrcaSlicer, not Bambu Studio.** Upstream's default, with A1 profiles. `bambu-studio-api` has the same API and tag scheme; switch the image if projects saved in Bambu Studio do not slice (task 4.4).

**State.** `/var/lib/bambuddy/data` and `/var/lib/bambuddy/logs`, owned by `bambuddy`, mode `0700`. The data directory holds the SQLite database with the printer's access code, the print archive and the signing keys.

**Backup from Bambuddy's own files.** restic would read the live SQLite database in the middle of a write. Bambuddy writes a complete ZIP on a schedule, set once in the UI: daily at 01:30, before restic's 02:30, keeping 2. The container gets the host's time zone (`TZ`); without it 01:30 would be UTC, which is 02:30 or 03:30 here. Only `/var/lib/bambuddy/data/backups` goes into `backup.paths`. ZIP files deduplicate badly, so keep the count low.

**nginx.** As `roles/artifact_keeper`'s vhost: tunnel listeners, WebSocket headers, `client_max_body_size 512m` (the slicer's own limit), `proxy_read_timeout 900s` (Bambuddy's stall timeout for slicing).

## Risks / Trade-offs

- [The FRITZ!Box or the printer refuses connections from the tunnel] → task 1.1 first. If it cannot be solved, this design does not work and Bambuddy needs a host at home with more memory than the Pi.
- [The printer's access code is on an internet-facing server] → accepted by the owner. It is readable by one uid and root only; replacing the code on the printer revokes it.
- [A compromised Bambuddy could reach the whole home LAN] → so could `carcosa` itself through the tunnel. The app is not reachable from the internet, and its container holds no host path but its own.
- [Home Assistant and Bambuddy compete for the printer's camera] → task 4.3. If only one can watch, Bambuddy's camera stays closed.
- [A print starts on a bed that is not empty] → the documentation says to look at the camera first.
- [A new version migrates the database and cannot go back] → take a manual backup in the UI before merging an update.

## Migration Plan

1. Tasks 1.1 and 1.2, then the role on `yuggoth`.
2. Production in the order of `proposal.md`, then the printer in the web interface.
3. Pi-hole records.

Rollback: remove the vhost link and `docker compose down`. The printer and Home Assistant are untouched.
