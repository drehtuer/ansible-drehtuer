# forgejo Specification

## Purpose

Run Forgejo on the host as the primary forge for private repositories and CI, reachable only through the WireGuard tunnel, with GitHub kept as a one-way public mirror and everything inside the forge managed from ansible-forgejo.

## Requirements

### Requirement: Pinned, checksum-verified release
The role SHALL install the Forgejo binary named by `forgejo.version` from Codeberg's release downloads for the host architecture and SHALL verify it against the sha256 pinned next to the version before installing it. A mismatch SHALL fail the run before the installed binary is replaced. The pin carries a `# renovate:` comment and `invoke check-pins` checks it against upstream.

#### Scenario: Checksum mismatch
- **WHEN** the downloaded binary's sha256 differs from the pinned value
- **THEN** the run fails and the previously installed binary keeps running

#### Scenario: Pin bump
- **WHEN** `forgejo.version` and its checksum are moved to a newer release
- **THEN** the role installs the new binary and restarts the service, which applies any database migrations on start

### Requirement: Refuse downgrades
Before replacing the binary, the role SHALL compare the installed version with `forgejo.version` and SHALL fail when the pin is older, naming the installed version. Forgejo refuses to start against a database migrated by a newer release, so a downgrade would leave the service down.

#### Scenario: Pin older than the installed release
- **GIVEN** the host runs a newer Forgejo than `forgejo.version`
- **WHEN** the role runs
- **THEN** it fails before touching the binary and names the installed version

### Requirement: Own system user and data directory
Forgejo SHALL run as the systemd service `forgejo` under the system user `git`, with its data, repositories and logs under `/var/lib/forgejo`, owned by `git` and not readable by other users.

#### Scenario: Service identity
- **WHEN** the role has converged
- **THEN** `systemctl show forgejo -p User` reports `git` and `/var/lib/forgejo` is mode `0750` or stricter

### Requirement: Configuration is owned by the repository
The role SHALL template `app.ini` completely, including `INSTALL_LOCK = true` and every generated secret (`SECRET_KEY`, `INTERNAL_TOKEN`, the JWT secrets) from vaulted inventory values. The file SHALL be owned by `root`, group `git`, mode `0640`, so Forgejo can read but not rewrite it; a missing value then fails visibly instead of being generated and lost on the next run.

#### Scenario: Web installer never offered
- **WHEN** Forgejo starts on a fresh host after the role has run
- **THEN** it serves the sign-in page, not the installation page

#### Scenario: Secrets stay out of logs
- **WHEN** the role writes `app.ini`
- **THEN** the task runs with `no_log` and no secret appears in `log/ansible.log`

### Requirement: PostgreSQL database
Forgejo SHALL use its own PostgreSQL database and account, created by the role, reached over loopback with `scram-sha-256` authentication. The account SHALL hold privileges on that database only.

#### Scenario: Database account scope
- **WHEN** the role has converged
- **THEN** the Forgejo account owns the Forgejo database and has no privileges on any other database

### Requirement: Loopback listener on its own port
Forgejo SHALL listen on `127.0.0.1` only, on `forgejo.http_port`, which SHALL NOT be `3000`: Grafana already holds `127.0.0.1:3000` with host networking, and Forgejo's default port would collide with it.

#### Scenario: Listener after a deploy
- **WHEN** the role has converged on a host that also runs Grafana
- **THEN** `ss -ltn` shows Forgejo on `127.0.0.1:<forgejo.http_port>` only and Grafana still on `127.0.0.1:3000`

### Requirement: Served on the tunnel addresses only
nginx SHALL serve `git.<domain>` for every served domain over TLS only on the tunnel addresses (`dns.vpn.server.ip4` and `ip6`, `10.7.0.1` and `fd9c:a40e:a2a8::1`) and proxy it to Forgejo. No server block SHALL serve Forgejo on a public address; there the name falls to the default server, which rejects the TLS handshake.

#### Scenario: From a WireGuard peer
- **WHEN** a peer connected to the tunnel opens `https://git.<domain>/`
- **THEN** it reaches Forgejo with the host's certificate

#### Scenario: From the internet
- **WHEN** a client outside the tunnel connects to the host's public address on 443 with SNI `git.<domain>`
- **THEN** the handshake is rejected and no Forgejo response is sent

### Requirement: nginx starts without the tunnel
Serving the tunnel addresses SHALL NOT make nginx depend on `wg0`, because nginx can start before `wg-quick@wg0` and a failed bind would stop every site, not only Forgejo. The tunnel `listen` directives SHALL NOT carry the `bind` parameter, so nginx serves them from its existing wildcard sockets (`*:443`, `[::]:443`) and never binds a tunnel address itself.

#### Scenario: Boot with the tunnel down
- **GIVEN** `wg-quick@wg0` has not started or has failed
- **WHEN** nginx starts
- **THEN** nginx runs and serves every public site, and `git.<domain>` answers once the tunnel is up

### Requirement: Certificate covers the forge name
`git` SHALL be listed in `http.letsencrypt.subdomains`, and the public zones SHALL carry `git.<domain>` as a CNAME to the apex for every served domain, so certbot's HTTP-01 challenge for the name is answered by the port-80 redirect vhost while the TLS service stays on the tunnel.

#### Scenario: Renewal
- **WHEN** certbot renews the shared certificate
- **THEN** the challenge for `git.<domain>` succeeds over the public address and the renewed certificate is the one nginx presents on the tunnel listener

### Requirement: Closed instance
Forgejo SHALL disable open registration, require signing in to view anything, and make new repositories private by default. The role SHALL create the first administrator from vaulted inventory values only when no administrator exists, without logging its password.

#### Scenario: Anonymous visitor on the tunnel
- **WHEN** a peer that is not signed in opens a repository URL
- **THEN** Forgejo redirects to the sign-in page

#### Scenario: Re-run with an existing administrator
- **WHEN** the role runs on a host whose administrator already exists
- **THEN** no account is created or changed

### Requirement: Actions are enabled
Forgejo Actions SHALL be enabled with `DEFAULT_ACTIONS_URL` set to `https://github.com`, so `uses:` references pinned to GitHub actions keep resolving. A queued job SHALL wait for a runner for `forgejo.actions.abandoned_job_timeout` before it is abandoned, long enough to cover a runner host that is off over a weekend.

#### Scenario: Job for an absent runner
- **GIVEN** a job targets a label whose only runner is offline
- **WHEN** the runner comes back within the timeout
- **THEN** the job runs instead of having been cancelled

### Requirement: OIDC ID tokens for jobs
Forgejo SHALL issue OIDC ID tokens to jobs whose workflow sets `enable-openid-connect`, with the issuer `<ROOT_URL>api/actions` and a lifetime of `forgejo.actions.id_token_lifetime`, so services can trust a job's repository and ref without a stored secret.

#### Scenario: Token request
- **WHEN** a job with `enable-openid-connect` requests a token from `ACTIONS_ID_TOKEN_REQUEST_URL`
- **THEN** it receives a signed JWT whose issuer is `https://git.<primary domain>/api/actions` and whose claims name the repository and ref

#### Scenario: Workflow without the opt-in
- **WHEN** a job's workflow does not set `enable-openid-connect`
- **THEN** the job has no `ACTIONS_ID_TOKEN_REQUEST_URL` in its environment

### Requirement: Push mirrors without credentials here
Push mirroring SHALL be enabled on the server. The credentials a push mirror uses SHALL NOT be stored in this repository: they are set per repository in Forgejo's mirror settings by ansible-forgejo, and no CI job is given them.

#### Scenario: Inventory review
- **WHEN** the inventories of this repository are searched for a GitHub token
- **THEN** none is found, and the mirror still pushes to GitHub

### Requirement: The forge's content is managed elsewhere
The role SHALL manage the server only: binary, configuration, database, service, nginx and the first administrator. Organisations, repositories, users and bot accounts, branch and tag protection, protected file patterns, Actions secrets and workflow files SHALL be left to ansible-forgejo, and a run of this role SHALL NOT change them.

#### Scenario: Re-run after ansible-forgejo
- **GIVEN** ansible-forgejo has configured branch protection and bot accounts
- **WHEN** this role runs again
- **THEN** those settings are unchanged

### Requirement: Metrics behind a token
Forgejo's `/metrics` endpoint SHALL be enabled and SHALL require the bearer token from the vaulted `forgejo.metrics.token`, so it is not readable by every signed-in user or tunnel peer.

#### Scenario: Unauthenticated request
- **WHEN** `/metrics` is requested without the token
- **THEN** Forgejo answers 401

### Requirement: Git over HTTPS and SSH
Forgejo SHALL offer HTTPS and SSH clone URLs. SSH SHALL go through the system `sshd` on port 22; Forgejo's built-in SSH server SHALL stay off, and Forgejo SHALL NOT write an `authorized_keys` file. The user `git` SHALL have a login shell, which `sshd` needs to run a key's forced command, and no password.

#### Scenario: Clone over SSH
- **GIVEN** an account whose SSH key is stored in Forgejo
- **WHEN** a WireGuard peer clones `git@git.<domain>:<owner>/<repo>.git` with that key
- **THEN** the clone succeeds for a repository the account may read, and is refused for any other

#### Scenario: Shell attempt
- **WHEN** the same key is used for `ssh git@git.<domain>` with or without a command
- **THEN** Forgejo answers and no shell or other command runs

#### Scenario: Listening ports
- **WHEN** the listening sockets of the host are listed
- **THEN** Forgejo listens on its loopback HTTP port only
