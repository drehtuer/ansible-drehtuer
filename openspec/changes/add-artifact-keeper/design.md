# Design

## Context

See `proposal.md` for why. The host already has every pattern this role needs:
- `roles/monitoring` installs Prometheus from a pinned, checksum-verified upstream release, and runs Grafana with `docker compose` from an image pinned by digest on loopback, behind an nginx vhost.
- `roles/docker` says a port that only nginx needs is published on `127.0.0.1` and needs no firewall entry.
- `roles/backup` snapshots `backup.paths` minus `backup.excludes`, after dumping the databases.
- `add-postgresql` provides the database server.
- `add-forgejo` provides the WireGuard-only vhost pattern (a tunnel listener and no public server block), the catch-all on the tunnel addresses, the split DNS, and the OIDC issuer.

Artifact Keeper's own defaults that matter here:
- `BIND_ADDRESS=0.0.0.0:8080`.
- `GRPC_BIND_IP` and `METRICS_BIND_IP` both default to `0.0.0.0`.
- The metrics listener exists only when `METRICS_PORT` is set (upstream example: 9091).
- `STORAGE_BACKEND=filesystem` with `STORAGE_PATH=/var/lib/artifact-keeper/artifacts`. Filesystem storage is documented as already isolated per repository.
- OpenSearch is optional; without it, search falls back to PostgreSQL.
- Lifecycle policies have the condition types `max_age_days` and `no_downloads_days`, and can be assigned per repository.

## Goals / Non-Goals

**Goals:**
- One service for cache and internal registry, with the backend as a plain systemd service like Prometheus.
- Nothing listens beyond loopback except nginx on the tunnel addresses.
- Losing the cache costs only a refill; losing a hosted package is restored from backup.

**Non-Goals:**
- Vulnerability scanning in Artifact Keeper (Trivy, Grype, OpenSCAP). Dependency vulnerabilities are checked on pull requests (`add-pr-security-checks`) and by Renovate's OSV alerts.
- Replication to peer instances.
- S3 storage.
- Making the cache reachable from the internet.
- Public package hosting. Public artifacts go to GitHub releases.

## Decisions

**Backend as a systemd service from the release tarball, not the container image.** The release ships `linux-amd64` and `linux-arm64` tarballs with `.sha256` files and a cosign-signed `checksums.txt`, which fits the pinned-release pattern and `tests/check_pins.py`. A container would put the backend on the system Docker daemon for no gain. *Alternative:* the upstream compose file. Rejected, because it also brings PostgreSQL, OpenSearch and the scanners as containers.

**Three loopback listeners, explicit ports.**
- `BIND_ADDRESS=127.0.0.1:<artifact_keeper.port>`, `GRPC_BIND_IP=127.0.0.1`, `METRICS_BIND_IP=127.0.0.1`, with `METRICS_PORT` set so Prometheus has an endpoint without authentication.
- The ports avoid 8080 (`http.stub_status`), 3000 (Grafana), 9090/9093/9100/9115 (Prometheus, Alertmanager, node_exporter, blackbox) and 6379/5432/3306.
- The values live in role defaults and `meta/argument_specs.yml`.

**No search engine.** The number of artifacts is small. PostgreSQL full-text search avoids a JVM service with its own patching.

**Web interface as a container on the system Docker.** The web interface is a Next.js standalone server shipped only as an image. It runs like Grafana: compose, pinned by tag and index digest, on host networking with `HOSTNAME=127.0.0.1` and `PORT=<artifact_keeper.web.port>` (not 3000), `restart: unless-stopped`. A published port on a bridge network would not do, because the container has to reach the backend on the host's loopback. Its API base URL points at the nginx name, so the browser talks to a single origin.

**One vhost, split by path, on the tunnel only.**
- nginx serves `artifacts.<domain>` on `10.7.0.1:443` and `[fd9c:a40e:a2a8::1]:443`.
- API and format paths (`/api/`, the Maven, PyPI, npm, Cargo and OCI `/v2/` paths) go to the backend; the rest goes to the web interface.
- No public server block is added. As for `git.<domain>` in `add-forgejo`, the port-80 redirect vhost, which declares every certificate name, answers the ACME challenge and redirects everything else with 301 to `https://`, where the default server rejects the handshake.
- *Alternative:* separate origins for the web interface and the downloads. That would also need cross-origin cookies. The download headers give the same protection with one origin.

**Download headers at nginx, not trusted to the application.** `X-Content-Type-Options: nosniff`, `Content-Disposition: attachment` and `Content-Security-Policy: sandbox` go on every location that serves package bytes. Upstream has fixed stored-HTML issues before; this keeps the protection independent of that fix.

**Repository layout.**
- *Remote:* `maven-central`, `google-maven`, `gradle-plugins`, `pypi-org`, `npmjs`, `docker-hub`, `ghcr`, `crates-io`. Keys are unique, so the remotes cannot share `pypi` and `npm` with the virtual repositories.
- *Hosted:* `maven-internal`, `pypi-internal`, `npm-internal`, `oci-internal`, `cargo-internal`.
- *Virtual, used by clients:* `maven` (hosted, then central, google, gradle), `pypi`, `npm`, `oci`, `cargo`.
- They are created through the REST API by this role, idempotently: read, then create what is missing. The repositories are server configuration in the same way the vhost is. ansible-forgejo only consumes the URLs. The list is in the role's `vars`, not in the inventory: it is the same on every host, and the clients and the backup know the names.
- All of them can be read without signing in, from the tunnel and the host. A hosted repository an anonymous client could not read would be skipped by the virtual one, and the build would get an upstream package of the same name.

**Eviction only on remotes.** A `no_downloads_days` policy of 180 is assigned to each remote repository by name. No global policy exists, because a global policy reaches hosted repositories too. The role fails if it finds any global policy, or any policy on a hosted repository.

**Publishing by OIDC.**
- Artifact Keeper trusts Forgejo's issuer `https://git.<domain>/api/actions`, with its own URL as the audience.
- Each project in `artifact_keeper.publishers` gets a group with write access to its hosted repositories, and a mapping on the claims `repository` and `ref: refs/heads/main`. The role creates both.
- *Measured on the lab (task 1.2, Artifact Keeper 1.13.4, Forgejo 15.0.15):* a job on `main` gets a 15-minute token and uploads (201). It is refused on a remote and on another hosted repository (403). A job on another branch gets no token (401). So the fallback below is not needed.
- **Protected tags cannot be told apart.** Forgejo sends `ref_protected: "false"` for a tag that a tag protection covers, and mappings compare exact values only, so `v*` cannot be expressed either. A mapping for tags therefore accepts every tag of the project (`ref_type: tag`). It is off by default (`tags: false`) and is meant for a project whose tag protection covers `*`. Verified: with that rule, a collaborator with write access could not push any tag. ansible-forgejo sets the rule.
- The issuer is on a private address, which Artifact Keeper refuses to contact by default. `AK_SSRF_ALLOW_PRIVATE_CIDRS` admits the two tunnel addresses and nothing else.
- *Measured on the lab Forgejo (`add-forgejo` task 6.3, Forgejo 15.0.14):* the token is RS256, `iss` is `https://git.<domain>/api/actions`, `aud` is the `audience` the job asks for, and `sub` is `repo:<owner>/<repo>:ref:<ref>`. The other claims are `actor`, `base_ref`, `event_name`, `head_ref`, `ref` (`refs/heads/main`), `ref_protected` (a *string*, `"false"`/`"true"`), `ref_type`, `repository` (`<owner>/<repo>`), `repository_owner`, `run_attempt`, `run_id`, `run_number`, `sha`, `workflow` and `workflow_ref` (`<owner>/<repo>/.forgejo/workflows/<file>@<ref>`), plus `exp`/`iat`/`nbf`. Discovery is at `<issuer>/.well-known/openid-configuration` and the keys at `<issuer>/.well-known/keys`; both answer without signing in, although the instance requires it for everything else. GitHub's tokens carry the same names for these, so a GitHub-shaped check on `repository` and `ref` should apply unchanged; a check on `ref_protected` must compare a string.
- *Fallback, if it cannot be configured for a non-GitHub issuer:* one write token per repository, scoped to that repository's hosted packages, created by this role and handed to ansible-forgejo through the vault, never stored in the project repository.

**Released versions immutable.** Hosted repositories refuse re-uploads of an existing version. Measured on the lab (task 1.3): Maven, PyPI and npm answer 409, for the same bytes too, and Maven even after the version was deleted. Cargo has the same check in the source and was not tried. Container tags can be moved, as the OCI specification allows; only digests are fixed.

**Public release copy runs in ansible-forgejo.** A job there downloads the artifact from Artifact Keeper and attaches it to a GitHub release. It first waits until the tag exists on the GitHub mirror (polling the GitHub API) and creates the release for that existing tag, so the release never creates a tag of its own that the next mirror push would conflict with.

**The runner switches the client settings on.** GitHub workflows and Dev Containers use the same images as the runners and cannot reach the cache, so nothing in an image may apply by itself. `roles/forgejo_runner` sets variables for every job (`forgejo_runner.package_cache.url`):
- *npm and pip* read `NPM_CONFIG_REGISTRY` and `PIP_INDEX_URL` themselves, in any image. `NPM_CONFIG_OMIT_LOCKFILE_REGISTRY_RESOLVED` keeps the cache's address out of a `package-lock.json` a job writes, so it installs on GitHub too.
- *Gradle and Maven* need a file. The `android` image of BuildContainers carries an init script and a `settings.xml` that do nothing unless `ARTIFACT_KEEPER_URL` (and for Maven `ARTIFACT_KEEPER_MIRROR_OF`) is set. The init script replaces the addresses of the known public repositories only, so a project's order and content filters stay. A build that declares no plugin repository at all keeps Gradle's built-in portal and bypasses the cache.
- *Container images* are pulled by the runner's own Podman, so its mirrors are a file on the host, not in an image. Podman falls back to the registry when the cache does not answer; the package clients do not.
- *uv is left out.* For a locked project it downloads from the addresses in `uv.lock` (`files.pythonhosted.org`) whatever the index setting is, and `uv lock --check` fails when the index is another one than the lock file names. Measured in the job image on the lab.
- *Cargo* has no variable for replacing a source and needs a file. No image has Rust yet, so its settings come with the first one that does.
- *Alternative:* images only the runners use. Rejected: every image twice, and workflows would name another one on Forgejo than on GitHub.

**Patch cadence.** Renovate proposes the backend pin and the web image digest. Given loopback and tunnel-only exposure they are merged when convenient, about monthly, unless an advisory affects a single-user, tunnel-only setup. Every version change dumps the database first, as the spec requires.

## Risks / Trade-offs

- [The project is young, has one main author and releases several times a week] → The cache is disposable, hosted packages are backed up, and clients only know URLs. nginx can move those URLs to another implementation without client changes.
- [A lifecycle policy assigned by mistake deletes own releases] → Policies are assigned per remote by name, and the role fails on any global policy or any policy on a hosted repository.
- [A cache bug serves the wrong file] → Clients verify lock-file hashes (`uv.lock`, `Cargo.lock`, `package-lock.json`, image digests). The Android projects are advised to enable Gradle dependency verification.
- [Migrations cannot be reverted] → Dump before upgrade. Rehearse each upgrade on `yuggoth` with a restored copy of the dump and the hosted storage.
- [The web image digest and the backend version drift apart] → Pin them together and move them in one Renovate group.

## Migration Plan

1. Deploy on `yuggoth` against the lab Forgejo.
2. Deploy on `carcosa`: nothing uses it yet.
3. Set `forgejo_runner.package_cache.url`, once Artifact Keeper runs on the host. npm, pip and image pulls use the cache from then on. Gradle and Maven follow with the first job image that carries their settings, and use the public repositories until then, so the image can be published before or after.
4. Publish the first internal package.

Rollback before step 3 is removing the role. After step 3 it is emptying that setting, since projects and images themselves never changed.

## Open Questions

None. What the lab answered:

- **Storage paths (task 1.1).** Hosted repositories are at `STORAGE_PATH/<key>/`, by name. Everything cached is under `STORAGE_PATH/proxy-cache/`. So `backup.paths` names `STORAGE_PATH`, and `backup.excludes` names `proxy-cache`, `proxy-cache-staging` and `.incoming`. A hosted repository added later is in the backup without a change there.
- **OIDC and immutable versions:** under "Publishing by OIDC" and "Released versions immutable".
