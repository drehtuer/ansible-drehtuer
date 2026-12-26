# Run Artifact Keeper as package cache and internal registry

## Why

CI jobs on GitHub have run into rate limits, Maven Central's among them. Maven Central limits downloads per source IP, and GitHub's hosted runners share their IPs with everyone else. Moving the runners to `carcosa` fixes most of that by itself. A local cache cuts the rest, speeds up builds, and drops what has not been used for months.

The projects need:
- Maven for the Android apps: Maven Central, Google's Maven repository and the Gradle Plugin Portal;
- PyPI, npm and container images;
- Cargo, for the planned Rust work.

The same server also hosts our own packages, internal only.

Artifact Keeper (MIT, Rust) covers all of these formats, has a `no_downloads_days` lifecycle policy that also evicts cached proxy entries, and needs only PostgreSQL. It is young (started January 2026) and publishes security advisories often. Two things make that acceptable:
- **It's reachable only from localhost and WireGuard.** Most of its advisories are permission bugs between users, and only one person uses it.
- **Upgrades are planned, not rushed.** Updates arrive as Renovate pull requests, merged roughly monthly, with a backup before each upgrade.

## What Changes

- **Backend.** A new role `artifact_keeper` installs the backend from the pinned `linux-amd64` release tarball, verified against its `.sha256`; the release also has a cosign-signed `checksums.txt`. It runs as a systemd service under its own user.
  - `BIND_ADDRESS` is set to `127.0.0.1` on a port other than 8080, which `http.stub_status` already uses. The upstream default is `0.0.0.0:8080`, so leaving it unset would listen on every address.
  - It uses a PostgreSQL database and account from `add-postgresql`.
  - OpenSearch is not used: search falls back to PostgreSQL's full-text search.
  - The vulnerability scanners (Trivy, Grype, OpenSCAP) are not used.
- **Web interface.** The Next.js server ships as a container image. It runs on the system Docker (`roles/docker`), pinned by digest and bound to `127.0.0.1`, like Grafana.
- **Reachable only through WireGuard.** nginx serves `artifacts.<domain>` for every served domain on the tunnel addresses only, with the same split DNS as `add-forgejo`. Publicly it gets what every certificate name gets: on port 80 the port-80 redirect vhost, which declares every certificate name, answers the ACME challenge and redirects everything else with 301 to `https://`, where the default server rejects the handshake.
- **Download headers.** Package download paths get `X-Content-Type-Options: nosniff`, `Content-Disposition: attachment` and `Content-Security-Policy: sandbox`. Cached upstream files and uploaded packages share an origin with the web interface, and an HTML or SVG file among them must not run as a page while someone is logged in.
- **Repositories:**
  - *Remote (proxy):* Maven Central, Google's Maven repository, the Gradle Plugin Portal, PyPI, the npm registry, Docker Hub, `ghcr.io` and crates.io.
  - *Hosted:* our own Maven, PyPI, npm, OCI and Cargo packages.
  - *Virtual:* per format, combining both, for clients to use.
  - They are created through the REST API. Which repository owns that configuration, this one or ansible-forgejo, is decided in `design.md`.
- **Lifecycle.** `no_downloads_days` (180) is assigned to each remote repository. A policy is never assigned globally and never to a hosted repository, because a policy that reaches a hosted repository deletes our own releases.
- **Backups:**
  - The PostgreSQL dumps cover the database.
  - The hosted repositories' storage joins `backup.paths`.
  - The proxy cache is excluded, since it refills on the next build. **Open:** whether the storage is laid out per repository, so the cache can be excluded by path.
- **Publishing:**
  - Only jobs on `main` or on a protected tag write to hosted repositories. Agents push branches in the same repository, and a write token visible to their workflows could replace packages other projects depend on.
  - **OIDC login, no stored secret.**
    - Forgejo issues ID tokens to jobs that opt in (`add-forgejo`, issuer `https://git.<domain>/api/actions`).
    - Artifact Keeper trusts that issuer and grants write only to tokens whose claims name a `main` ref or a protected tag of the repository the hosted repository belongs to.
    - Its login action targets GitHub, so the issuer, the audience and the claim mapping have to be configurable for Forgejo. Verify on the lab first.
    - Only if it cannot be made to accept Forgejo's tokens: one write token per repository, scoped to that repository's hosted packages, held by ansible-forgejo.
  - Released versions are immutable, if Artifact Keeper can enforce that (to verify).
- **Public releases.** A job in ansible-forgejo copies the artifact from Artifact Keeper to a GitHub release. It runs only after the push mirror has pushed the tag, because otherwise the release creates the tag itself and the next mirror push conflicts.
- **Clients.** The runner sets variables for every job that send npm, pip, Gradle and Maven to the cache, and its Podman pulls images through it. Gradle and Maven need a file, which the job images carry and which does nothing without the variables, because GitHub uses the same images. uv is left out, and Cargo waits for the first image with Rust (see `design.md`). Projects keep building on GitHub unchanged.
- **Upgrades.** Database migrations cannot be undone: each upgrade is backup first, then upgrade, rehearsed on `yuggoth` with a copy.
- **Monitoring.** The metrics listener is scraped, with an alert when it is down.

## Capabilities

### New Capabilities

- `artifact-keeper`:
  - installation, binding and exposure;
  - the web interface;
  - download headers;
  - repository layout and lifecycle rules;
  - backup scope;
  - who may publish.

### Modified Capabilities

- `backup`: a new requirement puts the hosted storage into the snapshot and excludes the proxy cache. It is a separate requirement rather than an edit of "Snapshot scope" and "Excludes", which `add-forgejo` and `add-postgresql` also touch.
- `monitoring`: an Artifact Keeper scrape job and its alert.
- `nsd`: "Both zones offer the same names" lists `artifacts`. The delta is written against the text `add-forgejo` leaves behind, with `git` in the list.

## Impact

- New `roles/artifact_keeper` and `playbooks/artifact_keeper.yml`.
- `dns.vpn.local_names` gains `artifacts`. That is inventory data: `add-forgejo`'s requirement "Tunnel-only names resolve to the tunnel addresses" already covers every name in that list, so `dns` needs no delta here.
- `http.letsencrypt.subdomains` and `nsd.zones` gain `artifacts`.
- The pin goes in `.github/renovate.json5` and `tests/check_pins.py`. The web image digest is pinned like Grafana's.
- `roles/forgejo_runner` gains `package_cache`, and the `android` image in BuildContainers the Gradle and Maven settings.
- The Android projects should enable Gradle dependency verification (`verification-metadata.xml`), so a wrong jar from the cache or from upstream is caught. That is a change in those repositories, not here.
- **Verified on `yuggoth`, then `carcosa`:**
  - npm, pip, Gradle and Maven downloads and an image pull through the cache;
  - a lifecycle preview that matches only remote repositories;
  - a hosted package restored from backup.
- No maintenance window. Depends on `add-postgresql` and `add-forgejo` (shared exposure pattern, OIDC answer).
