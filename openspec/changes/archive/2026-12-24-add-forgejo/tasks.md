# Tasks

## 1. Role skeleton and pin

- [x] 1.1 Create `roles/forgejo` (`defaults/main.yml`, `meta/argument_specs.yml`, `tasks/main.yml`, `handlers/main.yml`, `templates/`), with `forgejo.version` and the per-architecture sha256 carrying a `# renovate:` comment. Verify: `ansible-lint roles/forgejo` passes.
  - Done: `roles/forgejo` (+ `vars/main.yml` for the architecture map), pinned to v15.0.14 LTS. Checksums checked by hand against Codeberg's `.sha256` files and the release's detached signature (Forgejo release key `EB114F5E6C0DC2BCDD183550A4B61A2DC5923710`). `invoke lint` (ansible-lint production profile) passes.
- [x] 1.2 Add the pin to `.github/renovate.json5` (Forgejo releases on `codeberg.org/forgejo/forgejo`, LTS line only) and the upstream `.sha256` source to `tests/check_pins.py`. Verify: `invoke check-pins` passes and fails when the checksum is altered by one character.
  - Done: Renovate `gitea-releases` with `registryUrls: ['https://codeberg.org']`, `allowedVersions: '<16'`. `invoke check-pins` passes (4 Forgejo pins), and reports `checksums.amd64 is …9, upstream says …8` with the test inventory's checksum altered by one character.
- [x] 1.3 Add the inventory keys to `inventories/group_vars/production/forgejo.yml`, `inventories/group_vars/testlab/forgejo.yml` and `inventories/test/group_vars/all/forgejo.yml`. The vaulted values (`SECRET_KEY`, `INTERNAL_TOKEN`, JWT secrets, database password, admin password, metrics token) are separate per environment, and the test copy uses throwaway values allowlisted in `.gitleaks.toml` with a reason. Verify: `invoke lint` passes, and `gitleaks git --redact` in the Dev Container reports nothing; `invoke lint` does not run gitleaks, so the `security.yml` run on the pull request is the final check.
  - Done: production and testlab secrets generated separately and vaulted (`ansible-vault encrypt_string`, never printed); `inventories/test` uses readable fakes (`not-the-real-…`), which gitleaks does not flag, so `.gitleaks.toml` needed no entry. `invoke lint` passes and `gitleaks git --redact` reports nothing new; the `security.yml` run on the pull request remains the final check.

## 2. Install and configure Forgejo

- [x] 2.1 Create the system user `git` and `/var/lib/forgejo` (mode `0750`). Download the binary, verify its checksum, and fail on a mismatch before replacing the installed binary. Verify: a run with a wrong checksum fails and leaves the old binary in place.
  - Verified on `hastur` (instead of `yuggoth`, which another task holds): with the testlab checksum altered by one character the run fails at "Install the pinned Forgejo release" (`did not match …`), and `/usr/local/bin/forgejo` keeps its sha256 and the service stays active.
- [x] 2.2 Refuse a downgrade by comparing `forgejo --version` with the pin before replacing the binary. Verify: lowering the pin on an installed lab host fails with the installed version named.
  - Verified on `hastur`: with the pin lowered to 15.0.13 the run fails before the download: "Forgejo 15.0.14 is installed, newer than the pinned 15.0.13 …".
- [x] 2.3 Template `app.ini` (`root:git`, `0640`, `no_log`) with:
  - `INSTALL_LOCK`, `HTTP_ADDR=127.0.0.1`, `HTTP_PORT=3001`, `ROOT_URL=https://git.<primary domain>/`;
  - SSH disabled, registration disabled, sign-in required to view, new repositories private;
  - mirroring enabled, metrics with token;
  - `[actions]`: `ENABLED`, `DEFAULT_ACTIONS_URL=https://github.com`, the abandoned-job timeout `96h`, `ID_TOKEN_EXPIRATION_TIME`.

  Verify: `invoke test-static` renders it, and the abandoned-job key name matches Forgejo's configuration cheat sheet for the pinned release.
  - Done, plus `LANDING_PAGE = login`. `ABANDONED_JOB_TIMEOUT` is the key in v15.0.14's `custom/conf/app.example.ini` (default `24h`). Rendered by `invoke test-static`. On `hastur` no secret appears in `log/ansible.log` (each value from the host's `app.ini` grepped for, 0 hits), and `/install` redirects: the installer is never offered.
- [x] 2.4 Create Forgejo's PostgreSQL database and account through the pattern from `add-postgresql`. Verify: the account has privileges on the Forgejo database only.
  - Verified on `hastur`: `forgejo` is LOGIN only (no superuser, createdb, createrole, replication), its password is SCRAM, it owns `forgejo` (128 tables), and `datacl` of `forgejo` is `{=T/forgejo,forgejo=CTc/forgejo}` (PUBLIC has no CONNECT). Login over 127.0.0.1 and ::1 works with the password and fails with a wrong one.
- [x] 2.5 Install the systemd unit `forgejo` (User `git`), enabled and started, with a restart handler on binary or `app.ini` changes. Verify: `ss -ltn` shows `127.0.0.1:3001` and Grafana still on `127.0.0.1:3000`.
  - Verified on `hastur`: `systemctl show forgejo -p User` is `git`; `ss -ltn` shows `127.0.0.1:3001` and Grafana still on `127.0.0.1:3000`. Handlers are flushed before the start task, so a first install no longer restarts Forgejo in the middle of its first migration.
- [x] 2.6 Add `forgejo` to `upgrade.services_stopped` in the production and testlab inventories, so it does not write while `roles/upgrade` moves the PostgreSQL cluster (`add-postgresql`). Verify: `invoke lint` passes and the list renders in a check-mode run of `playbooks/upgrade.yml --tags=release-upgrade` against `hastur`.
  - Done in the host_vars of `carcosa` and `hastur`, the only places that set the list. Verified: the check-mode run of `playbooks/upgrade.yml --tags=release-upgrade` against `hastur` lists `dovecot` and `forgejo` (skipped, target already reached). Note: the upgrade role stops each listed unit unconditionally, so it would fail on `carcosa` until Forgejo is deployed there.
- [x] 2.7 Create the first administrator with `forgejo admin user create --admin` only when no administrator exists (`no_log`). Verify: a second run reports no change.
  - Verified on `hastur`: the first run created `lab-admin`; the second run reported `changed=0`.

## 3. Exposure: nginx, certificate, DNS

- [x] 3.1 In `roles/http`, give `default_server.conf` a `listen <tunnel address>:443 ssl default_server` for both tunnel addresses (`dns.vpn.server.ip4` and `ip6`), without `bind`, whenever `dns.vpn.local_names` is not empty. Add the vhost `git.<domain>` for every served domain, listening only on `10.7.0.1:443` and `[fd9c:a40e:a2a8::1]:443`, proxying to `127.0.0.1:3001` with the shared TLS settings and the HSTS header. The `listen` directives carry no `bind` parameter. Verify: `nginx -t` passes and `ss -ltn` shows the same listening sockets as before.
  - Done; the `git.<domain>` vhost is in `roles/forgejo` (see design.md, "Decided while implementing"), the tunnel listens of the catch-all in `roles/http`. `invoke test-static` asserts no `bind`/`reuseport` on any listen, the catch-all's tunnel `default_server`, and that the Forgejo vhost listens on the two tunnel addresses only. On `hastur`: `nginx -t` passes and `ss -ltn` before and after differs by `127.0.0.1:3001` alone.
- [x] 3.2 On the lab, from a WireGuard peer, open TLS to the tunnel address with an unknown SNI, with `www.<domain>` and with no SNI. Verify: each handshake is rejected, and `git.<domain>` still answers. Then, with the vhost from 3.1 in place and `wg-quick@wg0` stopped, restart nginx. Verify: `systemctl restart nginx` succeeds, the public sites answer, and `ss -ltn` shows no socket on `10.7.0.1:443` or `[fd9c:a40e:a2a8::1]:443`, only the wildcard ones. Only if the restart fails, add `net.ipv4.ip_nonlocal_bind=1` and `net.ipv6.ip_nonlocal_bind=1` through a sysctl drop-in and record why in `design.md`.
  - Verified on `hastur` from a throwaway WireGuard peer (a network namespace on the guest, `wg set` at runtime, removed afterwards), both address families: an unknown SNI, `www.lab.lan` and no SNI are rejected on `10.7.0.1:443` and `[fd9c:a40e:a2a8::1]:443`; `git.lab.lan` and `git.lab.test` complete the handshake. With `wg-quick@wg0` stopped `systemctl restart nginx` succeeds, the public sites answer, and only `0.0.0.0:443` and `[::]:443` listen; once the tunnel is back the forge answers without an nginx reload. No sysctl drop-in was needed. Also after a reboot of `hastur`.
- [x] 3.3 Add `git` to `http.letsencrypt.subdomains`, and `git` as a CNAME to the apex to both zones in `nsd.zones`, like the other served subdomains. Bump the serials. Verify: `dig git.drehtuer.net @<a public resolver>` returns the public address before certbot runs.
  - In the repository: `git` in `http.letsencrypt.subdomains` (carcosa, testlab, test) and the `git` CNAME in both production zones, serials 2026122201. **Not verified:** the public `dig` needs the records published from `carcosa` (group 7). Publish them and let the secondaries pick them up *before* the `http` playbook runs on `carcosa`, or certbot fails for the whole certificate. The lab certificate is self-signed (`lab.sh seed-certs`) and carries `git.*`.
  - Verified 2026-12-22, after the `nsd` deploy in 7.1 and before certbot ran: `dig git.drehtuer.net` and `git.drehtuer.de` at 1.1.1.1 and 9.9.9.9 return the CNAME to the apex and `88.198.12.17`.
- [x] 3.4 Add `dns.vpn.local_names` to `roles/dns` (defaults, argument spec, every `dns.yml` inventory copy) and render a `local-zone`/`local-data` per name with the tunnel addresses. Verify: `unbound-checkconf` passes and `invoke test-static` asserts no override is rendered when `dns.vpn.enabled` is false.
  - Done in the defaults and both `dns.yml` inventory copies; `roles/dns` has no argument spec to extend. `invoke test-static` renders unbound with `dns.vpn.enabled` false and asserts no `local-zone`/`local-data`, and with it on asserts a `static` override for every name. On `hastur`, `unbound-checkconf` passes (the role validates), and `getent hosts git.lab.lan` on the host returns `fd9c:a40e:a2a8::1`.
- [x] 3.5 Add `playbooks/forgejo.yml` and import it into the `site-*.yml` stage that runs after `database`, `http` and `dns`. Verify: `invoke lint` passes.
  - Done: last import of `site-web.yml` (after `http`; `database` and `dns` run in `site-platform.yml` before it), and in `lab.sh`'s `PLAYBOOKS`. `invoke lint` passes.

## 4. Backup and monitoring

- [x] 4.1 Add `/var/lib/forgejo` to `backup.paths`, and Forgejo's `indexers`, `queues` and `sessions` directories to `backup.excludes`, in every `backup.yml` inventory copy. Verify: `invoke test-static` shows the paths in the rendered exclude file.
  - Done in the role defaults and the production, testlab and test copies: `/var/lib/forgejo/data/{indexers,queues,sessions}`. `invoke test-static` asserts them in the rendered exclude file.
- [x] 4.2 Add `monitoring.exporters.forgejo` to `roles/monitoring`. The scrape job reads the bearer token from a file (mode `0640`, group `prometheus`), never inlined in `prometheus.yml`. Verify: `promtool check config` passes, and the token does not appear in the rendered `prometheus.yml`.
  - Done: `credentials_file: /etc/prometheus/forgejo-metrics.token` (root:prometheus 0640, written before `prometheus.yml` so `promtool check config` finds it); `forgejo` added to `ServiceExporterDown`. `invoke test-static` asserts the file is named and the token absent. On `hastur` the role's `promtool check config` validation passed and the `forgejo` target is `up`.
- [x] 4.3 Add the restore notes (database dump, then `/var/lib/forgejo`, then `forgejo doctor check --all`) to `doc/BACKUP.adoc`, and a Forgejo section to the documentation included from `README.adoc`. Verify: `invoke docs` builds without warnings.
  - Done: `doc/FORGEJO.adoc` (in the Antora nav and the README), the scope row and restore step in `doc/BACKUP.adoc`. `invoke docs` builds without warnings.
- [x] 4.4 Run `invoke lint` and `invoke test-static`.
  - Both pass.

## 5. Deploy to the lab

- [x] 5.1 Deploy with `invoke run-playbook --playbook=playbooks/forgejo.yml --hosts=yuggoth` (and `dns`, `http`, `backup`, `monitoring`). Verify: the service runs and `invoke check-drift` reports no changes on a second run.
  - Verified on `hastur` (reset to a pristine 26.04 first, then the whole stack): `forgejo`, `dns`, `http`, `backup`, `monitoring` deployed; a second `forgejo` run reports `changed=0`, and `invoke check-drift --hosts=hastur` reports `changed=0` for `forgejo`, `dns`, `http`, `backup`, `monitoring` and `system`.
- [x] 5.2 From a WireGuard peer of the lab host, resolve `git.<lab domain>` and confirm:
  - the tunnel address is returned;
  - the sign-in page loads;
  - an anonymous request to a repository URL redirects to sign-in;
  - `/metrics` without the token answers 401.
  - Verified from the throwaway peer, resolving through `10.7.0.1`: `git.lab.lan` is `10.7.0.1` / `fd9c:a40e:a2a8::1`; `/` redirects to `/user/login` ("Sign in - Forgejo") over both families, with HSTS; an anonymous request for the private repository `lab-admin/protect-test` redirects to sign-in and `git ls-remote` asks for credentials; `/metrics` without the token answers 401.
- [x] 5.3 From outside the tunnel, connect to the lab host's address on 443 with SNI `git.<lab domain>`. Verify: the handshake is rejected.
  - Verified on `hastur`: SNI `git.lab.lan` on the guest's own address (`10.0.2.15:443`) and from the peer namespace over the non-tunnel veth (`192.168.250.1:443`) is rejected (`unrecognized name`); port 80 there redirects to HTTPS and serves the ACME path. The VM's NAT networking cannot be reached from outside the container, so these stand in for "from the internet".
- [x] 5.4 Confirm a backup run snapshots `/var/lib/forgejo` without the excluded directories, and that `forgejo` shows `up` in Prometheus.
  - Verified on `hastur`: the snapshot holds `/var/lib/forgejo` (13 entries under `data/`) and none of `indexers`, `queues`, `sessions`; `forgejo.dump` is in `/var/backups/postgresql` from the same run; Prometheus reports the `forgejo` target `up`.

## 6. Settle on the lab instance what later changes rely on

- [x] 6.1 Create a test repository, a bot account with push rights limited to `agent/*`, and a protection rule on `agent/*` with protected file patterns for `.forgejo/workflows/**`. Verify: a push that changes an existing workflow file is rejected, and so is one that adds a new one. Record who is exempt in `move-ci-to-forgejo/design.md`.
  - Verified on `hastur` (repository `lab-admin/protect-test`, bot `agent`). Pushes onto an existing `agent/*` branch that change, add or delete a workflow (or add `.github/…`, `pyproject.toml`) are rejected, also through the contents API. Nobody is exempt, the repository owner and site admin included. **Two findings for `move-ci-to-forgejo`:** creating an `agent/*` branch is rejected whenever its base contains a protected file, and rule precedence makes both `*` and `**` unusable as the planned catch-all. Recorded in `move-ci-to-forgejo/design.md`.
- [x] 6.2 Open a pull request from a fork of the test repository whose workflow prints whether a repository secret is set. Verify: the secret is not available to it.
  - Verified on `hastur` with a one-off `forgejo-runner` v13.3.0 (host mode, throwaway user, checksum-verified; removed afterwards): the fork's `pull_request` run waits for approval, and once approved it runs with the secret absent (`false`), while a same-repository pull request gets it (`true`). Recorded in `move-ci-to-forgejo/design.md`.
- [x] 6.3 Run a workflow with `enable-openid-connect`, request a token with an explicit audience, and decode it. Verify: the issuer is `https://git.<lab domain>/api/actions` and the repository and ref claims are present. Record the claim names for `add-artifact-keeper`.
  - Verified on `hastur` with the same runner: `iss` `https://git.lab.lan/api/actions`, RS256, `aud` as requested, `sub` `repo:<owner>/<repo>:ref:<ref>`, `repository` and `ref` present; a job without `enable-openid-connect` has no `ACTIONS_ID_TOKEN_REQUEST_URL`. Claim names recorded in `add-artifact-keeper/design.md`.

## 7. Deploy to production

- [x] 7.1 Publish the `git` records in both zones and confirm Hetzner's secondaries serve the new serial. Then run the `http` playbook. Verify: the renewed certificate lists `git.drehtuer.net` and `git.drehtuer.de`.
  - 2026-12-22, from `main` 393037f.
  - **Check mode first.** Besides the `git` CNAME and the serial, the `nsd` run also removed the `_smtp._tls` TLS-RPT records, which `main` had dropped on 2026-12-20 (e2d26c9) without deploying.
  - **Serials.** The secondaries served 2026122000, not the zone file's 2026120601, because the scheduled re-signing had raised the signed serial. The deploy signed both zones as 2026122200. `ns1.first-ns.de`, `robotns2.second-ns.de` and `robotns3.second-ns.com` serve 2026122200 for both zones, with the `git` CNAME and no `_smtp._tls`.
  - **Certificate.** The `http` run (`failed=0`) expanded the certificate. It was issued 2026-12-22 11:35 UTC, lists `git.drehtuer.net` and `git.drehtuer.de`, and nginx serves it.
  - **Public sites.** `drehtuer.net`, `drehtuer.de` and `cloud.drehtuer.net` still answer.
- [x] 7.2 Deploy to `carcosa` with `--hosts=production`: the `dns`, `forgejo`, `backup` and `monitoring` playbooks. Verify:
  - from a WireGuard peer, `https://git.drehtuer.net/` serves the sign-in page with the shared certificate;
  - from the internet, the handshake for `git.drehtuer.net` is rejected;
  - on `carcosa` itself, `getent hosts git.drehtuer.net` returns `10.7.0.1`.
  - Deployed 2026-12-22 from `main` 393037f, in order `dns`, `forgejo` (`changed=16`), `backup`, `monitoring`, all `failed=0`. `check-drift` of `forgejo` afterwards reports `changed=0`.
  - **On `carcosa`:**
    - `forgejo` is active on `127.0.0.1:3001`, and Grafana is still on `:3000`.
    - Through the tunnel addresses (`curl --resolve` to `10.7.0.1` and `[fd9c:a40e:a2a8::1]`), `git.drehtuer.net` and `git.drehtuer.de` redirect to the sign-in page ("Sign in - Forgejo") and the certificate verifies.
    - `/metrics` without the token answers 401.
    - `www` through a tunnel address is refused.
    - Prometheus has `up{job="forgejo"}` 1, and no alert fires.
  - **From the internet:** a TLS handshake for `git.drehtuer.net` and `git.drehtuer.de` on `88.198.12.17` and `2a01:4f8:222:1fcb::2` gets alert 112 (unrecognized name), while `www` still gets the certificate.
  - **From a WireGuard peer (2026-12-24):** the user's workstation, on the LAN routed through the tunnel, resolves both names to `10.7.0.1` / `fd9c:a40e:a2a8::1` and gets the sign-in page (200) with a certificate that verifies, over IPv4 and IPv6. From the same machine the public addresses still reject the handshake for both names.
  - **`getent` (2026-12-24):** before #291 was deployed it still returned the public or the tunnel address at random. `dns` was deployed from `main` fbc31db, after `yuggoth`: `resolvectl domain` shows `Global: ~.`, and 12 lookups in a row, each after a cache flush, returned only the tunnel addresses.
  - **Forgejo 15.0.15 (2026-12-24):** `forgejo` deployed from the same commit. On `yuggoth` first, as an upgrade over 15.0.14: a repository created before it still clones and accepts a push. On `carcosa` the version is 15.0.15, both playbooks report `changed=0` in `check-drift` afterwards, and the checks above were made on this release.
- [x] 7.3 After the next scheduled backup, confirm `/var/lib/forgejo` is in the snapshot, `forgejo` is `up` in Prometheus, and no alert fires.
  - Verified 2026-12-24: the scheduled snapshots of 2026-12-23 and 2026-12-24 list `/var/lib/forgejo` and `/var/backups/postgresql`, which holds `forgejo.dump`. `up{job="forgejo"}` is 1, and was at every scrape of the two days before the upgrade. Only `Watchdog` fires; `UpgradesNotApplied` (six Ubuntu security updates) is pending and not Forgejo's.
- [x] 7.4 Reboot `carcosa` in a quiet hour and confirm nginx and Forgejo come back whether or not `wg0` is up first.
  - Verified with the reboot of 2026-12-24 04:02: nginx tested its configuration at 04:02:16, before `wg0` got its addresses at 04:02:18, and started at 04:02:32; `forgejo` started at 04:02:28 with no restart. No unit failed. nginx starting with `wg0` down altogether was verified on `hastur` (3.2), not on `carcosa`.

## Workflow follow-up

- Archive the change (`openspec archive add-forgejo`) once group 7 is verified on `carcosa`.
- `backup` "Snapshot scope" is also modified by `add-postgresql` (archived before this change, which depends on it) and `move-nextcloud-to-postgresql`. Each delta carries the whole requirement: before archiving, copy it again from the spec as it then stands and re-apply this change's additions (`/var/lib/forgejo`, the "Forgejo repositories" scenario), so `add-postgresql`'s PostgreSQL dump directory is not undone.
