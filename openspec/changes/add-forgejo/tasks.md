# Tasks

## 1. Role skeleton and pin

- [ ] 1.1 Create `roles/forgejo` (`defaults/main.yml`, `meta/argument_specs.yml`, `tasks/main.yml`, `handlers/main.yml`, `templates/`), with `forgejo.version` and the per-architecture sha256 carrying a `# renovate:` comment. Verify: `ansible-lint roles/forgejo` passes.
- [ ] 1.2 Add the pin to `.github/renovate.json5` (Forgejo releases on `codeberg.org/forgejo/forgejo`, LTS line only) and the upstream `.sha256` source to `tests/check_pins.py`. Verify: `invoke check-pins` passes and fails when the checksum is altered by one character.
- [ ] 1.3 Add the inventory keys to `inventories/group_vars/production/forgejo.yml`, `inventories/group_vars/testlab/forgejo.yml` and `inventories/test/group_vars/all/forgejo.yml`. The vaulted values (`SECRET_KEY`, `INTERNAL_TOKEN`, JWT secrets, database password, admin password, metrics token) are separate per environment, and the test copy uses throwaway values allowlisted in `.gitleaks.toml` with a reason. Verify: `invoke lint` passes, and `gitleaks git --redact` in the Dev Container reports nothing; `invoke lint` does not run gitleaks, so the `security.yml` run on the pull request is the final check.

## 2. Install and configure Forgejo

- [ ] 2.1 Create the system user `git` and `/var/lib/forgejo` (mode `0750`). Download the binary, verify its checksum, and fail on a mismatch before replacing the installed binary. Verify: a run with a wrong checksum fails and leaves the old binary in place.
- [ ] 2.2 Refuse a downgrade by comparing `forgejo --version` with the pin before replacing the binary. Verify: lowering the pin on an installed lab host fails with the installed version named.
- [ ] 2.3 Template `app.ini` (`root:git`, `0640`, `no_log`) with:
  - `INSTALL_LOCK`, `HTTP_ADDR=127.0.0.1`, `HTTP_PORT=3001`, `ROOT_URL=https://git.<primary domain>/`;
  - SSH disabled, registration disabled, sign-in required to view, new repositories private;
  - mirroring enabled, metrics with token;
  - `[actions]`: `ENABLED`, `DEFAULT_ACTIONS_URL=https://github.com`, the abandoned-job timeout `96h`, `ID_TOKEN_EXPIRATION_TIME`.

  Verify: `invoke test-static` renders it, and the abandoned-job key name matches Forgejo's configuration cheat sheet for the pinned release.
- [ ] 2.4 Create Forgejo's PostgreSQL database and account through the pattern from `add-postgresql`. Verify: the account has privileges on the Forgejo database only.
- [ ] 2.5 Install the systemd unit `forgejo` (User `git`), enabled and started, with a restart handler on binary or `app.ini` changes. Verify: `ss -ltn` shows `127.0.0.1:3001` and Grafana still on `127.0.0.1:3000`.
- [ ] 2.6 Add `forgejo` to `upgrade.services_stopped` in the production and testlab inventories, so it does not write while `roles/upgrade` moves the PostgreSQL cluster (`add-postgresql`). Verify: `invoke lint` passes and the list renders in a check-mode run of `playbooks/upgrade.yml --tags=release-upgrade` against `hastur`.
- [ ] 2.7 Create the first administrator with `forgejo admin user create --admin` only when no administrator exists (`no_log`). Verify: a second run reports no change.

## 3. Exposure: nginx, certificate, DNS

- [ ] 3.1 In `roles/http`, give `default_server.conf` a `listen <tunnel address>:443 ssl default_server` for both tunnel addresses (`dns.vpn.server.ip4` and `ip6`), without `bind`, whenever `dns.vpn.local_names` is not empty. Add the vhost `git.<domain>` for every served domain, listening only on `10.7.0.1:443` and `[fd9c:a40e:a2a8::1]:443`, proxying to `127.0.0.1:3001` with the shared TLS settings and the HSTS header. The `listen` directives carry no `bind` parameter. Verify: `nginx -t` passes and `ss -ltn` shows the same listening sockets as before.
- [ ] 3.2 On the lab, from a WireGuard peer, open TLS to the tunnel address with an unknown SNI, with `www.<domain>` and with no SNI. Verify: each handshake is rejected, and `git.<domain>` still answers. Then, with the vhost from 3.1 in place and `wg-quick@wg0` stopped, restart nginx. Verify: `systemctl restart nginx` succeeds, the public sites answer, and `ss -ltn` shows no socket on `10.7.0.1:443` or `[fd9c:a40e:a2a8::1]:443`, only the wildcard ones. Only if the restart fails, add `net.ipv4.ip_nonlocal_bind=1` and `net.ipv6.ip_nonlocal_bind=1` through a sysctl drop-in and record why in `design.md`.
- [ ] 3.3 Add `git` to `http.letsencrypt.subdomains`, and `git` as a CNAME to the apex to both zones in `nsd.zones`, like the other served subdomains. Bump the serials. Verify: `dig git.drehtuer.net @<a public resolver>` returns the public address before certbot runs.
- [ ] 3.4 Add `dns.vpn.local_names` to `roles/dns` (defaults, argument spec, every `dns.yml` inventory copy) and render a `local-zone`/`local-data` per name with the tunnel addresses. Verify: `unbound-checkconf` passes and `invoke test-static` asserts no override is rendered when `dns.vpn.enabled` is false.
- [ ] 3.5 Add `playbooks/forgejo.yml` and import it into the `site-*.yml` stage that runs after `database`, `http` and `dns`. Verify: `invoke lint` passes.

## 4. Backup and monitoring

- [ ] 4.1 Add `/var/lib/forgejo` to `backup.paths`, and Forgejo's `indexers`, `queues` and `sessions` directories to `backup.excludes`, in every `backup.yml` inventory copy. Verify: `invoke test-static` shows the paths in the rendered exclude file.
- [ ] 4.2 Add `monitoring.exporters.forgejo` to `roles/monitoring`. The scrape job reads the bearer token from a file (mode `0640`, group `prometheus`), never inlined in `prometheus.yml`. Verify: `promtool check config` passes, and the token does not appear in the rendered `prometheus.yml`.
- [ ] 4.3 Add the restore notes (database dump, then `/var/lib/forgejo`, then `forgejo doctor check --all`) to `doc/BACKUP.adoc`, and a Forgejo section to the documentation included from `README.adoc`. Verify: `invoke docs` builds without warnings.
- [ ] 4.4 Run `invoke lint` and `invoke test-static`.

## 5. Deploy to the lab

- [ ] 5.1 Deploy with `invoke run-playbook --playbook=playbooks/forgejo.yml --hosts=yuggoth` (and `dns`, `http`, `backup`, `monitoring`). Verify: the service runs and `invoke check-drift` reports no changes on a second run.
- [ ] 5.2 From a WireGuard peer of the lab host, resolve `git.<lab domain>` and confirm:
  - the tunnel address is returned;
  - the sign-in page loads;
  - an anonymous request to a repository URL redirects to sign-in;
  - `/metrics` without the token answers 401.
- [ ] 5.3 From outside the tunnel, connect to the lab host's address on 443 with SNI `git.<lab domain>`. Verify: the handshake is rejected.
- [ ] 5.4 Confirm a backup run snapshots `/var/lib/forgejo` without the excluded directories, and that `forgejo` shows `up` in Prometheus.

## 6. Settle on the lab instance what later changes rely on

- [ ] 6.1 Create a test repository, a bot account with push rights limited to `agent/*`, and a protection rule on `agent/*` with protected file patterns for `.forgejo/workflows/**`. Verify: a push that changes an existing workflow file is rejected, and so is one that adds a new one. Record who is exempt in `move-ci-to-forgejo/design.md`.
- [ ] 6.2 Open a pull request from a fork of the test repository whose workflow prints whether a repository secret is set. Verify: the secret is not available to it.
- [ ] 6.3 Run a workflow with `enable-openid-connect`, request a token with an explicit audience, and decode it. Verify: the issuer is `https://git.<lab domain>/api/actions` and the repository and ref claims are present. Record the claim names for `add-artifact-keeper`.

## 7. Deploy to production

- [ ] 7.1 Publish the `git` records in both zones and confirm Hetzner's secondaries serve the new serial. Then run the `http` playbook. Verify: the renewed certificate lists `git.drehtuer.net` and `git.drehtuer.de`.
- [ ] 7.2 Deploy to `carcosa` with `--hosts=production`: the `dns`, `forgejo`, `backup` and `monitoring` playbooks. Verify:
  - from a WireGuard peer, `https://git.drehtuer.net/` serves the sign-in page with the shared certificate;
  - from the internet, the handshake for `git.drehtuer.net` is rejected;
  - on `carcosa` itself, `getent hosts git.drehtuer.net` returns `10.7.0.1`.
- [ ] 7.3 After the next scheduled backup, confirm `/var/lib/forgejo` is in the snapshot, `forgejo` is `up` in Prometheus, and no alert fires.
- [ ] 7.4 Reboot `carcosa` in a quiet hour and confirm nginx and Forgejo come back whether or not `wg0` is up first.

## Workflow follow-up

- Archive the change (`openspec archive add-forgejo`) once group 7 is verified on `carcosa`.
- `backup` "Snapshot scope" is also modified by `add-postgresql` (archived before this change, which depends on it) and `move-nextcloud-to-postgresql`. Each delta carries the whole requirement: before archiving, copy it again from the spec as it then stands and re-apply this change's additions (`/var/lib/forgejo`, the "Forgejo repositories" scenario), so `add-postgresql`'s PostgreSQL dump directory is not undone.
