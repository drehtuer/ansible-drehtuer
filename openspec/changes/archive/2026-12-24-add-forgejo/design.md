# Design

## Context

See `proposal.md` for why. What shapes the approach on `carcosa`:

- **nginx and certificates.** nginx (`roles/http`) serves every site on wildcard `listen 443`. On 443 a `default_server` rejects the TLS handshake for unknown names. On port 80 the redirect vhost declares exactly the certificate's names, serves `/.well-known/acme-challenge/` from the webroot and redirects everything else with 301 to HTTPS (`http` spec, "HTTP to HTTPS redirect"). The one shared certificate comes from certbot over HTTP-01, so every name on it must resolve publicly to the host (`served-domains`).
- **The tunnel.** `roles/wireguard` terminates the tunnel at `10.7.0.1` / `fd9c:a40e:a2a8::1`. unbound (`roles/dns`) already binds those addresses with `ip-freebind` and answers loopback and the tunnel ranges only.
- **The firewall** allow-list is per port, not per interface, so `443` is already open on `wg0`.
- **Grafana** runs with host networking on `127.0.0.1:3000`, which is also Forgejo's default port.
- **Pinned releases** follow the Prometheus pattern in `roles/monitoring`: version and per-architecture sha256 in the inventory, a `# renovate:` comment, and `tests/check_pins.py` comparing against upstream.
- **PostgreSQL** comes from `add-postgresql`.

## Goals / Non-Goals

**Goals:**
- A Forgejo instance that cannot be reached from the internet at all, yet keeps a publicly renewable certificate.
- Server configuration fully in this repository, with every secret vaulted.
- A clean boundary with ansible-forgejo, which manages what is inside the forge.

**Non-Goals:**
- Git over SSH (deferred, see Decisions).
- Runners (`add-forgejo-runners`) and porting CI (`move-ci-to-forgejo`).
- Configuring repositories, users, branch protection, secrets or mirrors. That belongs to ansible-forgejo.
- Forgejo's package registry: packages go to Artifact Keeper (`add-artifact-keeper`).

## Decisions

### Tunnel-only nginx listener, public port 80 unchanged
The Forgejo vhost listens on `10.7.0.1:443` and `[fd9c:a40e:a2a8::1]:443` only. Public requests for `git.<domain>`:
- on port 443 fall to the existing `default_server`, which rejects the handshake;
- on port 80 reach the existing redirect vhost, because `git` is on the certificate: it answers the ACME challenge, so the shared certificate keeps renewing, and redirects everything else with 301 to `https://`, where the handshake is rejected. No `http` delta is needed: that is what the redirect vhost already does for every certificate name.

**Alternatives considered:**
- Public listener with an IP allow-list in nginx: Forgejo stays on the internet, protected by a rule that is easy to get wrong.
- A separate certificate via DNS-01 against NSD: needs TSIG-signed dynamic updates and a second renewal path.
- Neither is needed when the existing default server already covers both ports.

### Wildcard sockets instead of ordering nginx after the tunnel
A socket bound to a tunnel address fails while `wg0` is down, and nginx then refuses to start at all, taking every public site with it. nginx avoids that on its own: every existing vhost listens on the wildcard `443` and `[::]:443`, and when a wildcard listener exists on a port, nginx opens only the wildcard socket and picks the server by the connection's local address. So `listen 10.7.0.1:443` opens no socket of its own, as long as it carries no `bind` parameter (or another option that forces a separate socket, such as `reuseport`). Lab task 3.2 confirms it with `ss -ltn` and the tunnel down.

### The catch-all on the tunnel addresses
nginx picks a server in two steps: first the servers whose `listen` matches the connection's local address and port, with a specific address winning over the wildcard, then the name among those. Once a vhost listens on `10.7.0.1:443`, a connection to that address only sees vhosts that listen there. The catch-all is declared on the wildcard only, so the Forgejo vhost would become the default there and answer every other SNI, a bare IP included, with the shared certificate. That is exactly the state the comment at the top of `default_server.conf.j2` describes.

So `default_server.conf` gets a `default_server` listen on both tunnel addresses for port 443, without `bind`, whenever a tunnel-only name exists (`http` delta, "Catch-all on the tunnel addresses"). A side effect: public sites no longer answer when reached through the tunnel address. Nothing needs that, since split DNS resolves them to the public addresses even for peers.

If a tunnel listener ever needs its own socket, `net.ipv4.ip_nonlocal_bind=1` and `net.ipv6.ip_nonlocal_bind=1` let nginx bind the address before it exists, for the same reason unbound uses `ip-freebind`. That is the fallback, not the plan.

**Rejected:** ordering `nginx.service` `After=wg-quick@wg0`. Ordering does not help when the tunnel fails to come up, and a `Requires=` would make a WireGuard problem take down mail-adjacent web services.

### Split DNS through unbound for everyone it serves
- `dns.vpn.local_names` lists the tunnel-only names. unbound answers them with the tunnel addresses (a `local-zone` per name with `local-data` A/AAAA).
- unbound only serves loopback and the tunnel, so peers and the host itself get the same answer. No unbound `view` is needed.
- The host itself must get the tunnel answer because runner jobs on `carcosa` resolve through it and must reach the tunnel listener, not the public default server.
- NSD keeps the public records, which certbot's challenge needs.

### Port and identity
- Forgejo listens on `127.0.0.1:3001` (`forgejo.http_port`), avoiding Grafana's `3000`.
- It runs as system user `git` with home `/var/lib/forgejo`. That name keeps the later SSH option (system `sshd` with `AuthorizedKeysCommand`) open without renaming anything.

### `app.ini` is read-only to Forgejo
Owned `root:git`, mode `0640`, with `INSTALL_LOCK = true` and every secret templated from vault. Forgejo writes missing secrets back into `app.ini` on first start when it can. A read-only file turns a missing value into a start failure, rather than a secret that exists only on the host and changes on the next run.

### Install from the release binary, Renovate keeps it current
- The source is Codeberg's release download (`forgejo-<version>-linux-amd64` and its `.sha256`), with Renovate's Forgejo/Gitea releases datasource for `codeberg.org/forgejo/forgejo`.
- Upgrades stay on the long-term-support line. The yearly hop to the next LTS (v15 to v19) is a deliberate pin change, not a Renovate patch PR.
- The role refuses a downgrade, because Forgejo cannot start on a database migrated forward.

### Actions settings
- `[actions] ENABLED = true` and `DEFAULT_ACTIONS_URL = https://github.com`, so existing SHA-pinned `uses:` references keep working.
- The abandoned-job timeout (the `ABANDONED_JOB_TIMEOUT` key inherited from Gitea; confirm the key name in Forgejo's configuration cheat sheet for the pinned release) is set to `96h`. That covers `Cthugha` being off over a weekend.
- OIDC ID tokens: workflows opt in with `enable-openid-connect`. `[actions] ID_TOKEN_EXPIRATION_TIME` stays at its 1 h default unless a consumer needs more. The issuer is derived from `ROOT_URL`, so `ROOT_URL` must stay `https://git.drehtuer.net/` (the primary domain); changing it invalidates every consumer's trust configuration.

### SSH deferred
HTTPS with personal access tokens covers the first stage: you, the bots and the runners. When SSH comes, the choice is:
- Forgejo's built-in SSH server on its own port: a second SSH implementation to keep at post-quantum key exchange;
- or the system `sshd` with `AuthorizedKeysCommand` for user `git`: one hardened daemon, but `roles/sshd` grows a special case.

### Ownership split
- **This role:** binary, `app.ini`, database, service, nginx vhost, DNS overrides, first administrator.
- **ansible-forgejo,** through Forgejo's API with its own vaulted administrator token: organisations, repositories, users and bot accounts, branch and tag protection, protected file patterns, Actions secrets, push mirrors and their GitHub tokens, workflow files.
- **ansible-github:** the GitHub mirror repositories.
- Splitting it this way keeps every forge-level credential out of this repository and its CI.

### Decided while implementing
- **The vhost lives in `roles/forgejo`**, not in `roles/http`, like every role that brings its own application (`cloud`, `spam`, `monitoring`). `roles/http` only gains the catch-all's tunnel listens. The role asserts `dns.vpn.enabled` and that every `git.<domain>` is in `dns.vpn.local_names` before it writes anything, since a vhost without the tunnel would have nothing to listen on.
- **The vhost includes `conf-server/ssl.conf` only**, and sets HSTS and `nosniff` itself. `security.conf`'s Content-Security-Policy would intersect with what Forgejo's frontend needs, and `general.conf`'s dot-file deny would hide every `.forgejo/` path in the repository browser.
- **The binary is a plain file at `/usr/local/bin/forgejo`, replaced by `get_url` with the checksum**, not a symlink to a versioned copy. `get_url` verifies into a temporary file and only then moves it over the installed one, which is the "fail before replacing" requirement for free. A symlink would be cheaper to roll back, but Forgejo writes its own resolved path into every repository's git hooks, and a versioned target breaks them on the next upgrade.
- **`ABANDONED_JOB_TIMEOUT`** is the key name in Forgejo 15's `app.example.ini` (default `24h`); `ID_TOKEN_EXPIRATION_TIME` is in seconds.
- **`LANDING_PAGE = login`.** With `REQUIRE_SIGNIN_VIEW` alone, `/` still served Forgejo's generic landing page to an anonymous visitor.
- **The rebuildable state is put in fixed places** (`[indexer]`, `[queue]`, `[session]` under `/var/lib/forgejo/data`), so `backup.excludes` can name them.
- **The first administrator's name and e-mail are vaulted too**, as `forgejo.admin.{name,email,password}`. Production uses `drehtuer` and `postmaster@drehtuer.net`; to review.
- **Renovate's `gitea-releases` datasource with `registryUrls: ['https://codeberg.org']`** and `allowedVersions: '<16'` keeps the pin on v15 LTS. The hop to v19 changes that range by hand.
- **`forgejo` in `upgrade.services_stopped`** is in the host_vars of `carcosa` and `hastur`, the only places that set the list. `roles/upgrade` stops each listed unit unconditionally, so on `carcosa` the upgrade fails at that task until Forgejo is deployed there.
- **On the lab host only**, `system.extra_names` (the `/etc/hosts` entries that let a lab guest resolve its own names) leaves out `dns.vpn.local_names`, or `/etc/hosts` would map `git.<domain>` to the public address ahead of unbound's tunnel answer.

## Risks / Trade-offs

- **A peer on another resolver gets the public answer and a rejected handshake.** → Documented: peers must use the tunnel's resolver, which the WireGuard client configuration already sets.
- **The snapshot can catch a repository mid-push.** Git objects are immutable and refs are updated atomically, so at worst the snapshot holds a slightly older ref. The database dump precedes the file snapshot, so a repository created in between exists on disk without a database row. → After a restore, run `forgejo doctor check --all`. The restore order goes into `doc/BACKUP.adoc`.
- **A release or certificate problem makes the forge unreachable while GitHub still holds the mirror.** → Pushing to GitHub directly remains possible during an outage. Forgejo's push mirror then has to be re-synced (force-push from Forgejo) once it is back.
- **Behaviour still to confirm on the lab instance:**
  - Forgejo's protected file patterns: do they reject a push to `agent/*` that changes or adds a protected file, and who is exempt?
  - Are secrets withheld from fork pull requests?
  - Does Artifact Keeper accept Forgejo's OIDC tokens?

  → Tasks in group 6 test each on the lab (`hastur`) before `move-ci-to-forgejo` and `add-artifact-keeper` rely on them.

## Migration Plan

Nothing existing switches over, so there is no rollback beyond stopping the service. Order:
1. `add-postgresql` deployed.
2. Lab deploy on `yuggoth`.
3. DNS records published and certificate renewed with the new name.
4. Production deploy.
5. ansible-forgejo takes over the forge's content.

## Open Questions

- Whether the documentation site also gets an internal vhost on the tunnel address next to Forgejo (`move-ci-to-forgejo`). That changes nothing here.
