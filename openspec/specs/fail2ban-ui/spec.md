# fail2ban-ui Specification

## Purpose

A web interface to view fail2ban's jails and bans and to ban or unban addresses, run as the `swissmakers/fail2ban-ui` container behind nginx at `f2b.<domain>` for every served domain.

## Requirements

### Requirement: Compose stack with a pinned image
The role SHALL run the UI as a Compose stack from `fail2ban_ui.compose_dir` (`/etc/fail2ban-ui`) using `fail2ban_ui.image` pinned by both `tag` and `digest`, where the digest is the multi-arch index digest so the pin holds on any architecture. Images SHALL be pulled only when missing, and the container SHALL restart `unless-stopped`.

#### Scenario: Converged host
- **WHEN** the role runs on a host that already has the pinned image
- **THEN** nothing is pulled from the registry and the running container uses the pinned digest

#### Scenario: Version bump
- **WHEN** the operator raises the version
- **THEN** both `tag` and `digest` are changed together

### Requirement: Persistent state kept apart from configuration
The container's own state SHALL live in `fail2ban_ui.config_dir` (`/opt/fail2ban-ui`, mode 0700, owned by root), separate from the compose directory the role owns and rewrites, so it survives a recreate.

#### Scenario: Container recreated
- **WHEN** the container is recreated by a compose change
- **THEN** its database and sessions in `/opt/fail2ban-ui` are retained

### Requirement: Loopback-only listener through host networking
The container SHALL use host networking with `BIND_ADDRESS=127.0.0.1` on `fail2ban_ui.port` (8090), so the UI listens on the host's loopback and nowhere else and needs no `firewall.docker.published` entry. On a bridge network that same bind address would make it unreachable from nginx, so the two settings SHALL change together.

#### Scenario: Listening sockets
- **WHEN** `ss -ltn` runs on the host
- **THEN** port 8090 is bound to `127.0.0.1` only

### Requirement: Reverse proxy per served domain
The role SHALL install an nginx vhost answering `<fail2ban_ui.subdomain>.<domain>` for every entry in `http.domains` on HTTPS (IPv4 and IPv6, HTTP/2), proxying to the loopback port with WebSocket upgrade headers so live ban events update, and SHALL validate the configuration with `nginx -t` on every run. The subdomain SHALL also be listed in `http.letsencrypt.subdomains`; nothing enforces that pairing.

#### Scenario: Live updates
- **WHEN** a ban happens while the UI is open in a browser
- **THEN** the page receives the event over the proxied WebSocket

#### Scenario: Invalid nginx configuration
- **WHEN** `nginx -t` fails after the vhost is written
- **THEN** the role fails rather than reporting success with the vhost unloaded

### Requirement: Basic auth is the whole access control
Every request to the vhost SHALL require HTTP basic auth against a vault-encrypted htpasswd file, installed decrypted as `root:www-data` mode 0640. The UI has no authentication of its own (upstream supports OIDC only and the host runs no identity provider), and it can ban any address or unban an attacker, so the role SHALL NOT serve it without basic auth.

#### Scenario: No credentials
- **WHEN** a client requests `https://f2b.<domain>/` without credentials
- **THEN** nginx answers 401

#### Scenario: Valid credentials
- **WHEN** a client sends the right credentials
- **THEN** the UI and its API answer through the proxy

### Requirement: Access to fail2ban
The container SHALL mount `/etc/fail2ban` and the control socket directory `/var/run/fail2ban` read-write, and `/var/log` read-only so it can show the log lines behind a ban. It depends on the `fail2ban` role's preserved runtime directory to keep reaching the socket after fail2ban restarts.

#### Scenario: Ban from the UI
- **WHEN** an authenticated operator bans an address in the UI
- **THEN** fail2ban applies the ban through its control socket

### Requirement: Read-plus-ban, not a configuration editor
The `fail2ban` role SHALL stay authoritative for `jail.local`; the UI writes its Global Settings (and per-jail `ignoreip`) into that file's `[DEFAULT]` section, and those edits are reverted at the next `playbooks/fail2ban.yml` run. Jail changes SHALL be made in `fail2ban.jails`. Starting the container SHALL NOT itself modify `jail.local`.

#### Scenario: Deploy the UI
- **WHEN** the role starts the container
- **THEN** `jail.local`'s modification time is unchanged and the fail2ban role reports no drift

### Requirement: No jail.d migration
The role SHALL NOT set `JAIL_AUTOMIGRATION`, which moves the UI's writes into `jail.d/*.local`, is marked experimental upstream, and would rank the UI's file above the role's `jail.local`. The role SHALL NOT set `CONTAINER` either, which the image sets itself.

#### Scenario: Rendered compose file
- **WHEN** `compose.yml` is rendered
- **THEN** it contains neither `JAIL_AUTOMIGRATION` nor `CONTAINER`

### Requirement: No outbound calls
The container SHALL be configured with `UPDATE_CHECK=false` and `DISABLE_EXTERNAL_IP_LOOKUP=true`, so it makes no outbound requests of its own.

#### Scenario: Idle container
- **WHEN** the UI runs without a user
- **THEN** it does not contact GitHub for release checks or an external IP lookup service

### Requirement: Survives Docker restarts
The container SHALL keep running when the `firewall` role restarts Docker after a rules change, relying on the `docker` role's `live-restore`.

#### Scenario: Firewall rules change
- **WHEN** the `firewall` role restarts dockerd
- **THEN** the fail2ban-ui container stays up
