# Tasks

## 1. Lab spikes for the open questions

- [x] 1.1 Run the pinned Artifact Keeper release on `yuggoth` by hand against the lab PostgreSQL. Create one remote and one hosted repository and record which directories under `STORAGE_PATH` each uses. Verify that the backup paths and excludes in task 4.1 can name them (by name, or by id read from the API).
- [x] 1.2 On the same instance, configure Forgejo's OIDC issuer (`https://git.<domain>/api/actions`) from the lab Forgejo. Verify that a job on `main` can upload and a job on another branch is refused. If the issuer cannot be configured, record that the per-repository token fallback in `design.md` applies.
- [x] 1.3 Try to upload an existing version to a hosted repository. Verify it is refused, or record that the publishing job's existence check in `design.md` applies.

## 2. Backend role

- [x] 2.1 Create `roles/artifact_keeper` (`defaults/main.yml`, `meta/argument_specs.yml`, `tasks/main.yml`, `handlers/main.yml`, `templates/`). Pin `artifact_keeper.version` with a `# renovate:` comment and per-architecture `checksums`, in the role defaults and in every inventory copy (`group_vars/production`, `group_vars/testlab`, `inventories/test`). Verify `invoke lint` passes.
- [x] 2.2 Add the Artifact Keeper entry to `UPSTREAM` in `tests/check_pins.py`, reading the release's `.sha256` files. Verify `invoke check-pins` passes for the pin and fails for a deliberately wrong checksum.
- [x] 2.3 Download and verify the tarball, install the binary, and create the service user and `/var/lib/artifact-keeper`. Verify that a wrong checksum fails the run before the installed binary changes (`invoke run-playbook --playbook=playbooks/artifact_keeper.yml --hosts=testlab_vm`).
- [x] 2.4 Template the systemd unit and a `0600` environment file written by a `no_log` task:
  - `BIND_ADDRESS`, `GRPC_BIND_IP` and `METRICS_BIND_IP` on `127.0.0.1`, with `METRICS_PORT` set and ports clear of 8080, 3000 and the monitoring ports;
  - `DATABASE_URL`, `JWT_SECRET` and the admin password from the vault;
  - no `OPENSEARCH_URL`.

  Verify `ss -ltnp` on `yuggoth` shows only loopback listeners for the service, and that `invoke check-drift` prints no secret.
- [x] 2.5 Create the database and account through the `database` role's PostgreSQL consumer pattern (`add-postgresql`). Verify the service starts and `/health` answers on loopback.
- [x] 2.6 Before installing a new version, dump the database to the PostgreSQL dump directory as `artifact-keeper-<installed>-to-<pinned>`. Verify on `yuggoth` by bumping to the next release: the dump exists before the restart.
- [x] 2.7 Add `artifact-keeper` to `upgrade.services_stopped` in the production and testlab inventories, so the backend does not write while `roles/upgrade` moves the PostgreSQL cluster (`add-postgresql`). Verify: `invoke lint` passes.
- [x] 2.8 Add a molecule scenario, or extend `tests/static.yml`, for the rendered unit and environment file (loopback addresses, no `OPENSEARCH_URL`). Verify `invoke test-static` and `invoke test-molecule` pass.

## 3. Web interface and nginx

- [x] 3.1 Add the web interface compose file, image pinned by tag and multi-arch digest, published on `127.0.0.1:<artifact_keeper.web.port>` (not 3000). Add the digest to `.github/renovate.json5`, grouped with the backend pin. Verify the container answers on loopback only.
- [x] 3.2 Add the nginx vhost template:
  - `artifacts.<domain>` for every `http.domains` entry on `10.7.0.1:443` and `[fd9c:a40e:a2a8::1]:443`;
  - API and format paths go to the backend, everything else to the web interface;
  - the download locations carry `nosniff`, `attachment` and `sandbox`;
  - no public server block: on `:80` the existing redirect vhost answers the ACME challenge and redirects the rest with 301, and on `:443` the default server rejects the handshake. Verify from outside the tunnel: `curl -sI http://artifacts.<domain>/` gives a 301, and `https://artifacts.<domain>/` fails the handshake.

  Verify `nginx -t` in the role and `invoke test-static`.
- [x] 3.3 Add `artifacts` to `http.letsencrypt.subdomains`, and as a CNAME to the apex to both zones in `nsd.zones`, raising both serials. Verify on `carcosa` that Let's Encrypt issues the certificate with the new names and that nginx, Dovecot and Postfix serve it.
- [x] 3.4 Add `artifacts` to `dns.vpn.local_names` in the inventories (the `roles/dns` override from `add-forgejo` then answers it with the tunnel addresses to WireGuard peers and to the host). Verify with `dig @10.7.0.1` from a peer, and with `dig` on the host itself.
- [x] 3.5 Allow `443` on `wg0` in the firewall allow-list if it is not already allowed. Verify a WireGuard peer reaches the web interface and an outside host gets no Artifact Keeper content.

## 4. Repositories, lifecycle, backup and monitoring

- [x] 4.1 Create the remote, hosted and virtual repositories through the REST API, idempotently, as listed in `design.md`. Verify that a second run reports no change.
- [x] 4.2 Assign a `no_downloads_days` policy of `artifact_keeper.cache.max_idle_days` (180) to each remote repository by name. Fail the run if any global policy exists, or any policy is assigned to a hosted repository. Verify with the lifecycle preview that only remote entries match.
- [x] 4.3 Add the hosted storage to `backup.paths` and the remote storage to `backup.excludes`, using the layout from task 1.1, in every inventory copy. Verify on `yuggoth`: a snapshot contains a hosted package and no cached one.
- [x] 4.4 Add the opt-in `artifact_keeper` scrape job to `roles/monitoring`. Verify the target is up, and that `ServiceExporterDown` fires when the service is stopped for more than 10 minutes on the lab.
- [x] 4.5 Document the service, its names, the restore of a hosted package and the upgrade procedure in `doc/` (AsciiDoc). Verify `invoke docs` renders it without warnings.

## 5. Clients

- [ ] 5.1 (done on the lab: with `forgejo_runner.package_cache` set, npm, pip, Gradle and Maven jobs and the image pulls went through the cache, NextAuthApp resolved its dependencies there unchanged, and with the variables unset the same image used the public repositories. Still to do: publish the image, and see an app build on GitHub in it) Have the runner send its jobs' package clients to Artifact Keeper, as `design.md` describes: variables in `roles/forgejo_runner`, a Gradle init script and Maven `settings.xml` in the `android` image of BuildContainers that do nothing without them, and mirrors for the runner's Podman. Verify that jobs on the lab runner fetch through Artifact Keeper (its access log), and that the same projects still build on GitHub.
- [x] 5.2 Add `playbooks/artifact_keeper.yml` and place it in the `site-*.yml` stage after the database, `http`, `docker` and Forgejo roles. Verify `invoke lint` passes and a `site.yml` run on a fresh `yuggoth` converges.

## 6. Verification

- [x] 6.1 On `yuggoth`, run the full role, publish a test package from a `main` job, delete it from storage, restore it from the latest snapshot, and fetch it again. Then run `invoke lint` and `invoke test-static`, and `invoke clean` afterwards.
- [x] 6.2 (from a LAN machine behind the FRITZ!Box, which is the WireGuard peer; the Pi-hole there needed the `artifacts` names first, see ansible-pihole) On `carcosa`, run `invoke run-playbook --playbook=playbooks/artifact_keeper.yml --hosts=production` (no maintenance window). Verify:
  - listeners are on loopback and the tunnel only;
  - a WireGuard peer reaches the web interface;
  - a runner build fetches through the cache;
  - the scrape target is up.

## Workflow follow-up

- Archive this change once task 6.2 is verified on `carcosa`, after `add-forgejo`. Its `nsd` delta modifies the same requirement as `add-forgejo`'s; if `add-forgejo` changed it again before archiving, copy the requirement again first.
