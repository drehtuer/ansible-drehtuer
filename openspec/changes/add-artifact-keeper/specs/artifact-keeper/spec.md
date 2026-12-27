# Spec Delta

## Purpose

Run Artifact Keeper on this host as the package cache for CI (Maven, PyPI, npm, container images, Cargo, Ansible collections) and as the internal registry for the owner's own packages, reachable only from the host itself and through the WireGuard tunnel.

## ADDED Requirements

### Requirement: Pinned, checksum-verified backend release
The role SHALL install the Artifact Keeper backend from the upstream Linux release tarball named by `artifact_keeper.version` for the host's architecture, verified against the sha256 in `artifact_keeper.checksums.<arch>` before it is unpacked. The version SHALL carry a `# renovate:` pin, and `tests/check_pins.py` SHALL have an upstream source for its checksums.

#### Scenario: Checksum mismatch
- **WHEN** the downloaded tarball does not match the pinned checksum
- **THEN** the run fails before the installed binary is replaced, and the running service is untouched

#### Scenario: New pin without an upstream source
- **WHEN** the pin exists but `tests/check_pins.py` has no entry for it
- **THEN** `invoke check-pins` fails, naming the dependency

### Requirement: Every backend listener is on loopback
The backend SHALL be configured with `BIND_ADDRESS` on `127.0.0.1` and with `GRPC_BIND_IP` and `METRICS_BIND_IP` set to `127.0.0.1`, because all three default to every interface. Its HTTP port SHALL NOT be 8080, which `http.stub_status` uses, and its metrics port SHALL NOT collide with another service on the host.

#### Scenario: Upstream defaults never apply
- **WHEN** the service starts
- **THEN** `ss -ltnp` shows its HTTP, gRPC and metrics listeners on `127.0.0.1` only

#### Scenario: stub_status keeps its port
- **WHEN** Artifact Keeper and the nginx exporter run on the same host
- **THEN** the exporter still reads `http://127.0.0.1:8080/stub_status`

### Requirement: PostgreSQL only, no search engine
The backend SHALL use its own PostgreSQL database and account, created as the `database` capability prescribes for PostgreSQL consumers, and SHALL run without OpenSearch or Meilisearch (`OPENSEARCH_URL` unset), so that search uses PostgreSQL's full-text search. No vulnerability scanner (Trivy, Grype, OpenSCAP) SHALL be configured.

#### Scenario: Searching for a package
- **WHEN** the web interface searches for a cached package
- **THEN** the result comes from PostgreSQL, and no search service runs on the host

### Requirement: Secrets reach the service through files only
The JWT secret, the initial admin password and the database password SHALL come from the vault and be written by `no_log` tasks to a root-owned environment or secret file, mode `0600`, read by the unit, never placed in the unit file, the command line or a task diff.

#### Scenario: Check mode diff
- **WHEN** `invoke check-drift` runs against the host
- **THEN** no secret value appears in its output

### Requirement: Web interface as a pinned loopback container
The web interface SHALL run with `docker compose` from an image pinned by tag and index digest, on host networking and listening on `127.0.0.1` only, on a port other than 3000, which Grafana uses, with `restart: unless-stopped` and `pull: missing`, as the Grafana container is run.

#### Scenario: Digest pin
- **WHEN** the upstream tag is moved to a new image
- **THEN** the host keeps running the pinned digest until the pin is changed in the repository

### Requirement: Reachable only through the tunnel
nginx SHALL serve `artifacts.<domain>` for every entry in `http.domains` over TLS only on the tunnel addresses (`10.7.0.1`, `fd9c:a40e:a2a8::1`), proxying the API and package paths to the backend and everything else to the web interface. No server block SHALL serve the name on a public address: there the port-80 redirect vhost, which declares every certificate name, answers the ACME challenge and redirects everything else with 301 to `https://`, where the default server rejects the handshake.

#### Scenario: Request from the internet
- **WHEN** a client on the internet requests `https://artifacts.<domain>/`
- **THEN** it gets no Artifact Keeper content

#### Scenario: Request from a WireGuard peer
- **WHEN** a WireGuard peer requests `https://artifacts.<domain>/`
- **THEN** it gets the web interface

#### Scenario: Certificate renewal
- **WHEN** certbot renews the shared certificate
- **THEN** the HTTP-01 challenge for `artifacts.<domain>` succeeds on the public address

### Requirement: Package downloads cannot run as pages
Every path that serves stored or cached package files SHALL carry `X-Content-Type-Options: nosniff`, `Content-Disposition: attachment` and `Content-Security-Policy: sandbox`, because uploaded and cached files share an origin with the logged-in web interface.

#### Scenario: Cached HTML or SVG file
- **WHEN** a browser opens the download URL of a cached package file that is HTML or SVG
- **THEN** the browser downloads it instead of rendering it, and no script in it runs

### Requirement: Remote, hosted and virtual repositories
The instance SHALL have one remote (proxy) repository per upstream listed in `artifact_keeper_remotes`. For each package format it SHALL have a hosted repository for the owner's packages and a virtual repository that serves hosted before remote, which clients use; GitHub's archives of release tags have only the remote. All of them SHALL be readable without signing in, so that a build is never given an upstream package in place of a hosted one it may not read.

#### Scenario: First and second fetch
- **WHEN** a build requests a package through a virtual repository twice
- **THEN** the first request is fetched from upstream and stored, and the second is served from the cache

#### Scenario: Own package shadows nothing silently
- **WHEN** a hosted package and an upstream package share a name
- **THEN** the virtual repository serves the hosted one, as its resolution order states

### Requirement: Release tags stay available without GitHub
The remote repository for GitHub's archives SHALL keep a fetched archive without checking it upstream again (`cache_ttl` in `artifact_keeper_remotes`), until the eviction policy removes it.

#### Scenario: GitHub is down
- **WHEN** a client requests an archive that was fetched before, and GitHub does not answer
- **THEN** Artifact Keeper serves it, however long ago it was fetched

### Requirement: Eviction applies to remote repositories only
Each remote repository SHALL have a lifecycle policy `no_downloads_days` of `artifact_keeper.cache.max_idle_days` (180). No lifecycle policy SHALL be global, and no lifecycle policy SHALL be assigned to a hosted repository.

#### Scenario: Idle cached artifact
- **WHEN** a cached artifact has not been downloaded for more than 180 days
- **THEN** the policy run removes it, and the next request fetches it from upstream again

#### Scenario: Old own release
- **WHEN** a hosted release has not been downloaded for a year
- **THEN** it is still in the hosted repository

### Requirement: Only main and protected tags publish
Writing to a hosted repository SHALL be allowed only for a CI job whose Forgejo OIDC token (issuer `https://git.<domain>/api/actions`) names a project listed in `artifact_keeper.publishers` and `refs/heads/main`. A project SHALL be able to publish from tags as well only when its entry sets `tags: true`, which is reserved for projects whose Forgejo tag protection covers every tag, because the token does not say whether a tag is protected.

#### Scenario: Agent branch
- **WHEN** a workflow running on an `agent/*` branch tries to upload a package
- **THEN** the upload is refused

#### Scenario: Another project's packages
- **WHEN** a listed project uploads to a hosted repository its entry does not name, or to a cache
- **THEN** the upload is refused

#### Scenario: Release from main
- **WHEN** a workflow on `main` uploads a new package version
- **THEN** the upload succeeds without any stored secret

### Requirement: Released versions are immutable
A hosted repository SHALL refuse an upload whose name and version already exist, so a published release cannot be replaced. Container image tags are exempt, since they can be moved by specification; our own images SHALL be referred to by digest.

#### Scenario: Re-upload of a release
- **WHEN** a job uploads version 1.2.0 of a package that already holds 1.2.0
- **THEN** the upload is refused and the stored artifact is unchanged

### Requirement: Database dump before every upgrade
When the pinned version differs from the installed one, the role SHALL dump the Artifact Keeper database to the dump directory before the new binary is installed, because its schema migrations cannot be reverted.

#### Scenario: Version bump
- **WHEN** the role runs with a newer pin
- **THEN** a dump named after the installed and the pinned version exists before the service restarts on the new binary

### Requirement: Runner jobs resolve through the cache
Where `forgejo_runner.package_cache.url` is set, the runner SHALL point npm, pip, Gradle, Maven and `ansible-galaxy` in its jobs at the virtual repositories, through variables it sets for every job. Projects SHALL NOT need their own cache settings. Settings carried by a job image SHALL do nothing without those variables, because GitHub and the Dev Containers use the same images and cannot reach the cache.

#### Scenario: Unchanged project
- **WHEN** an Android project with no cache settings builds on a Forgejo runner
- **THEN** its Gradle dependencies are fetched through Artifact Keeper

#### Scenario: Same project on GitHub
- **WHEN** the same project builds on GitHub, in the same image
- **THEN** it fetches from the public registries as before

#### Scenario: Lock file written by a job
- **WHEN** a job on the runner writes a `package-lock.json`
- **THEN** the file does not name the cache, and `npm ci` installs from it on GitHub

### Requirement: Runner images are pulled through the cache
Where `forgejo_runner.package_cache.url` is set, the runner's Podman SHALL pull images from Docker Hub and `ghcr.io` through Artifact Keeper, and from the registry itself when Artifact Keeper does not answer.

#### Scenario: Cache down
- **WHEN** Artifact Keeper is stopped and a job needs an image the runner does not have
- **THEN** Podman pulls it from the registry itself

### Requirement: uv and Cargo do not use the cache
The runner SHALL NOT point uv at the cache, because uv rejects a `uv.lock` made against another index. Cargo SHALL be pointed at the cache only by a job image that has Rust, because no variable replaces its registry.

#### Scenario: Locked uv project
- **WHEN** a job runs `uv sync --frozen` or `uv lock --check`
- **THEN** it behaves as on GitHub and does not use the cache
