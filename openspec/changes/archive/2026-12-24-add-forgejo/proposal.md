# Run Forgejo on carcosa as the primary forge

## Why

GitHub holds the repositories, runs CI on shared runners and keeps the CI secrets. The goal is the reverse:
- private repositories on `carcosa`;
- CI on hardware that is under our control (`add-forgejo-runners`);
- the secrets on our own server;
- a free choice of AI models instead of a platform that steers towards Copilot.

GitHub stays as the public mirror. Forgejo fits because it needs little upkeep:
- one Go binary;
- GitHub-Actions-style CI built in;
- a built-in push mirror;
- a yearly long-term-support line with security releases announced in advance (v15 LTS is supported until 2027-07-15; the next LTS, v19, is due in April 2027).

## What Changes

- A new role `forgejo` installs the release named by a pinned version from Codeberg's release downloads, verified against the published sha256. It is pinned with a `# renovate:` comment like Prometheus, so `invoke check-pins` needs an upstream checksum source for it.
- Forgejo runs as a systemd service under its own system user. Its data is in `/var/lib/forgejo` and `app.ini` is templated. The generated secrets (`SECRET_KEY`, `INTERNAL_TOKEN`, JWT secrets) and the database password are vaulted.
- **Database:** PostgreSQL from `add-postgresql`, with Forgejo's own database and account.
- **Reachable only through WireGuard:**
  - Forgejo binds `127.0.0.1`.
  - nginx serves `git.<domain>` for every served domain only on the tunnel addresses (`10.7.0.1`, `fd9c:a40e:a2a8::1`).
  - On the public addresses the name gets what every certificate name gets on port 80: the ACME challenge, so the shared certificate keeps renewing over HTTP-01, and a 301 to HTTPS for everything else, where the handshake is rejected.
  - `ROOT_URL` names the primary domain.
- **Split DNS:**
  - The public zones in `nsd.zones` carry `git.<domain>` as a CNAME to the apex, like the other served subdomains. "Every certificate name resolves before it is requested" requires that.
  - unbound answers the tunnel addresses for WireGuard peers, so a peer has to use the tunnel's resolver.
  - unbound gives `carcosa` itself the same tunnel answer. Its runner jobs reach Forgejo through the tunnel address. With the public answer they would hit the public default server, which rejects the handshake.
- **Access:** open registration is off and signing in is required to view anything. The first admin account comes from the vault.
- **Git over HTTPS only at first.** SSH is a later decision: Forgejo's built-in SSH server on its own port, or the system `sshd` with `AuthorizedKeysCommand`. Either has to meet `post-quantum-key-exchange`.
- **Actions enabled.**
  - `uses:` keeps resolving actions from github.com, so pinned actions work unchanged.
  - The time a queued job waits for a runner before it is abandoned is set long enough to cover `Cthugha` being off (a weekend), since `llm-local` jobs wait for it (`add-forgejo-runners`).
  - **Jobs can get OIDC ID tokens.** A workflow opts in with the `enable-openid-connect` key, not GitHub's `permissions: id-token: write`. Forgejo then provides `ACTIONS_ID_TOKEN_REQUEST_URL` and `ACTIONS_ID_TOKEN_REQUEST_TOKEN`. The issuer is `https://git.<domain>/api/actions`, and a token lives for `[actions] ID_TOKEN_EXPIRATION_TIME` (default 1 h). Services that trust the CI system, Artifact Keeper first (`add-artifact-keeper`), then accept a job's identity (repository, ref) instead of a stored secret.
- **Push mirror to GitHub**, one way, per repository. It uses a fine-grained GitHub token that can write only to the mirror repositories. The token lives in Forgejo's mirror settings and is never given to a CI job.
- **Ownership is split as on the GitHub side:**
  - this repository runs the server;
  - ansible-forgejo manages organisations, repositories, users and bot accounts, branch and tag protection, protected file patterns, Actions secrets, and the workflow files it writes;
  - ansible-github keeps managing the GitHub mirror repositories (settings, pull requests and Actions off).
- **Backup:** `/var/lib/forgejo` (repositories, LFS objects, attachments) joins `backup.paths`. The database is covered by the PostgreSQL dumps.
- **Monitoring:** Forgejo's `/metrics` endpoint is enabled with a token and scraped, with an alert when it is down.

## Capabilities

### New Capabilities

- `forgejo`: Forgejo installation, configuration, exposure through WireGuard only, push mirroring, Actions settings (including OIDC ID tokens) and the split of ownership with ansible-forgejo.

### Modified Capabilities

- `dns`: unbound answers the tunnel addresses for WireGuard-only names, to WireGuard peers and to the host itself.
- `nsd`: "Both zones offer the same names" lists `git`.
- `http`: the catch-all also becomes the `default_server` on the tunnel addresses, so the first tunnel vhost never answers for other names.
- `backup`: "Snapshot scope" includes Forgejo's data directory.
- `monitoring`: a Forgejo scrape job and its alert.

## Impact

- New `roles/forgejo` and `playbooks/forgejo.yml`, added to a `site-*.yml` stage after the database and `http` roles. Inventory keys go in `group_vars/{production,testlab}` and `inventories/test`.
- `http.letsencrypt.subdomains` gains `git`. `nsd.zones` gains the records for both domains.
- `.github/renovate.json5` gets the version pin; `tests/check_pins.py` gets the checksum source.
- **Firewall:** no change. The data-driven allow-list in `inventories/group_vars/all/firewall.yml` opens `443` on every interface, `wg0` included. Keeping Forgejo off the internet is nginx's job: its vhost listens only on the tunnel addresses, served from nginx's existing wildcard sockets.
- **Verified on `yuggoth` first, then `carcosa`.** In the lab, check the tunnel-only listener and the split DNS from a WireGuard peer of the lab host. No maintenance window: nothing existing changes. Depends on `add-postgresql`.
- **To settle on the lab instance before `move-ci-to-forgejo` relies on them:**
  - whether protected file patterns on `agent/*` reject a push that changes a protected file, including a newly added one, and who is exempt;
  - whether Artifact Keeper accepts Forgejo's OIDC tokens. Its login action is written for GitHub, so the issuer, the audience and the claim names it checks have to be configurable (`add-artifact-keeper`);
  - whether secrets are withheld from fork pull requests as on GitHub.
