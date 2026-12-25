## Purpose

Deploys and confines the agent worker on the host. The worker is an application maintained in its own repository: it turns a Forgejo issue assigned to the account `agent` into a Claude Code session, steered from a phone, whose result returns as a pull request. This capability covers what the host guarantees around it: the trigger, the disposable guest and its egress, the accounts and credentials, and what the agent's Forgejo account can reach.

## ADDED Requirements

### Requirement: Application from a pinned release
The role SHALL install the agent worker application from the release named by `agent_worker.app.version`, verified against `agent_worker.app.sha256`, on the host and in the golden image at the same version. It SHALL NOT build the application from source on the host.

#### Scenario: Version bump
- **WHEN** the version and checksum are raised together
- **THEN** the next run installs the new release on the host and builds a new golden image containing it

#### Scenario: Wrong checksum
- **WHEN** the downloaded release does not match `sha256`
- **THEN** the run fails before anything is installed

### Requirement: The trigger stays on the host
The webhook daemon SHALL listen only on `agent_worker.webhook.listen_address`, a loopback address no other service is bound to. The role SHALL install no nginx vhost, DNS name or firewall rule for it.

#### Scenario: Daemon not exposed
- **WHEN** `ss -ltn` runs on the host
- **THEN** the daemon's port is bound to that loopback address only

### Requirement: Signature checked first
A delivery SHALL be acted on only when its `X-Hub-Signature-256` header is a valid HMAC-SHA256 of the raw body under the vault-encrypted webhook secret. A delivery with a missing or wrong signature SHALL be rejected without queueing anything and without its payload being logged.

#### Scenario: Unsigned request
- **WHEN** a request arrives without `X-Hub-Signature-256` or with a wrong one
- **THEN** it is rejected and no job file is written

### Requirement: Only allowed senders on listed repositories start a job
A signed delivery SHALL queue a job only when it is an `issues` event with action `assigned`, `issue.assignee.login` is `agent_worker.forgejo_user`, `sender.login` is in `agent_worker.allowed_senders`, and the repository is in `agent_worker.repositories`. Every other signed delivery SHALL be acknowledged and dropped.

#### Scenario: Owner assigns an issue to the agent
- **WHEN** an allowed sender assigns an issue in a listed repository to `agent`
- **THEN** one job file is written for that issue

#### Scenario: Someone else assigns it
- **WHEN** an account not in `allowed_senders` assigns an issue to `agent`
- **THEN** no job file is written

#### Scenario: Assigned to someone else
- **WHEN** an allowed sender assigns an issue to another account
- **THEN** no job file is written

#### Scenario: Other changes to the issue
- **WHEN** an issue already assigned to `agent` is renamed, labelled, commented on or unassigned
- **THEN** no job file is written

### Requirement: The webhook only queues
Accepting a delivery SHALL do nothing but write one job file, named after the repository and the issue number, to the spool directory. The file SHALL stay until the job has ended. The webhook daemon SHALL run as its own unprivileged account with no access to the Forgejo token, the Claude token, `/dev/kvm` or the run directories.

#### Scenario: Second delivery for the same issue
- **WHEN** a delivery for an issue is accepted while a job for that issue is queued or running
- **THEN** no second job file is written

### Requirement: One assignment is one job
The worker SHALL start at most one job per assignment of `agent` to an issue, as recorded in the issue's timeline. A queued job whose assignment already had one SHALL be dropped without booting a guest.

#### Scenario: Another assignee is added after the job
- **WHEN** a job for an issue has ended, `agent` is still assigned, and an allowed sender assigns a second account
- **THEN** no guest is started

#### Scenario: Running an issue again
- **WHEN** an allowed sender removes `agent` from the issue and assigns it again
- **THEN** a new job starts

### Requirement: Disposable guest, one at a time
The role's guest launcher SHALL boot each job's guest from a new qcow2 overlay on the golden image, SHALL refuse to start a second guest while one runs, and SHALL delete the overlay when the guest stops, whether the job succeeded, failed or was killed.

#### Scenario: Second start
- **WHEN** a guest is started while another is running
- **THEN** the launcher refuses it and the first guest is unaffected

#### Scenario: Guest killed
- **WHEN** a guest is stopped by its timeout, by the operator or by a crash of the application
- **THEN** its overlay is removed

### Requirement: Guest bounded in size and time
The launcher SHALL cap the guest at `agent_worker.guest.cpus` vCPUs and `agent_worker.guest.memory`, and SHALL stop it after `agent_worker.job_timeout` regardless of the application. The worker's units SHALL run with a low `CPUWeight` and `IOWeight`, so production services win under contention.

#### Scenario: Runaway job
- **WHEN** a guest is still running at `job_timeout`
- **THEN** the launcher stops it and its overlay is removed

### Requirement: Guest reaches only the allow-list proxy
The guest's only network SHALL be QEMU user-mode networking with `restrict=on`, whose sole outbound route is a forward to the job's proxy on the host's loopback, plus one host-to-guest SSH forward bound to `127.0.0.1`. The guest SHALL have no bridge, tap device, FORWARD rule or NAT, so `roles/firewall` stays unchanged.

#### Scenario: Direct connection from the guest
- **WHEN** a process in the guest opens a TCP connection to any address other than the proxy
- **THEN** the connection fails

#### Scenario: Guest SSH forward
- **WHEN** `ss -ltn` runs on the host during a job
- **THEN** the guest's SSH forward is bound to `127.0.0.1` only

### Requirement: Egress by domain allow-list
Each job's proxy SHALL listen on `127.0.0.1` only and serve only `api.anthropic.com` plus the `egress` list the role rendered for that job's repository: `CONNECT` to port 443, plain HTTP to port 80, everything else denied, without intercepting TLS. The application SHALL select a list by repository, not supply one. The packaged `squid.service` SHALL stay masked.

#### Scenario: Allowed registry
- **WHEN** a job for a repository listing `pypi.org` and `files.pythonhosted.org` fetches a package
- **THEN** the proxy tunnels the connection

#### Scenario: Unlisted domain
- **WHEN** the guest asks the proxy for `CONNECT example.com:443`
- **THEN** the proxy denies it

#### Scenario: Allowed host on another port
- **WHEN** the guest asks for `CONNECT api.anthropic.com:22`
- **THEN** the proxy denies it

#### Scenario: Another repository's domains
- **WHEN** a job runs for a repository whose `egress` does not list a domain another repository lists
- **THEN** that domain is denied for this job

#### Scenario: Packaged service
- **WHEN** `systemctl is-enabled squid` runs on the host
- **THEN** it reports `masked`, and nothing listens on port 3128 on a public address

### Requirement: Golden image from pinned inputs
The role SHALL build the golden image from the Ubuntu cloud image pinned by URL and sha256, plus a provisioning boot that installs `agent_worker.guest.packages`, the pinned Claude Code, the pinned Agent SDK and the application release, and an unprivileged `agent` user. A changed input SHALL produce a new image; unchanged inputs SHALL rebuild nothing.

#### Scenario: Unchanged inputs
- **WHEN** the role runs twice with the same inputs
- **THEN** the second run builds no image

#### Scenario: No secret in the image
- **WHEN** the golden image is searched for the Claude token, the Forgejo token and the webhook secret
- **THEN** none is found

### Requirement: Clients connect through a restricted account
Clients SHALL reach sessions only by SSH to the host's WireGuard address as `agent-attach`, whose keys carry `restrict,pty`, `from=` limited to the WireGuard ranges, and a forced command running the application's attach entry point. The account SHALL hold no credential at rest: a Claude token renewed from a client passes through it into `token/incoming/` and is not kept.

#### Scenario: Host shell or forwarding
- **WHEN** a client with the `agent-attach` key asks for a host shell or a port forward
- **THEN** it gets neither: the forced command runs instead, and forwarding is refused

#### Scenario: Outside the tunnel
- **WHEN** a connection with the `agent-attach` key comes from an address outside the WireGuard ranges
- **THEN** the key is not accepted

### Requirement: No Forgejo credential reaches the guest
The Forgejo token of `agent` SHALL be readable only by `agent-worker` on the host. The role SHALL place no Forgejo credential in the golden image, the guest's seed or anything the guest can mount.

#### Scenario: Credentials inside a guest
- **WHEN** the guest's filesystem and environment are searched during a job
- **THEN** no Forgejo token is present

### Requirement: The agent works from a fork
The Forgejo account `agent` SHALL have read access only to each listed repository and SHALL propose changes from its own fork. Its token SHALL be limited to the listed repositories and those forks, with the scopes `write:repository` and `write:issue`.

#### Scenario: Push to the repository
- **WHEN** `agent` pushes any branch to a listed repository, or tries to merge a pull request there
- **THEN** Forgejo refuses it

#### Scenario: Agent changes a workflow
- **WHEN** a pull request from the fork adds or changes a file under `.forgejo/workflows/`
- **THEN** its run waits until the owner approves it, and an approved run has no secret of the repository

#### Scenario: Repository that is not listed
- **WHEN** the token is used on a private repository that is not in the list
- **THEN** Forgejo answers 404

### Requirement: Infrastructure failures surface as failed units
A failure of the worker's infrastructure (the golden image cannot be built, a guest does not boot, the application's dispatcher exits with an error) SHALL leave a systemd unit in the `failed` state, so the existing `SystemdUnitFailed` alert of `monitoring` reports it.

#### Scenario: Guest does not boot
- **WHEN** a guest does not answer on its SSH forward within the boot timeout
- **THEN** a unit of the worker ends `failed` and `SystemdUnitFailed` fires

### Requirement: Credentials vault-encrypted and per environment
The webhook secret, the Forgejo token of `agent` and the initial Claude Code token (`claude setup-token`) SHALL be vault-encrypted in `group_vars/production/` and `group_vars/testlab/` (lab values distinct from production), deployed `0600` to the account that uses each, and written by tasks with `no_log: true`.

#### Scenario: Lab deploy
- **WHEN** the role is deployed to a `testlab` host
- **THEN** none of the production credentials are sent to it

### Requirement: A renewed Claude token is not reverted by a deploy
The vault value SHALL only seed the Claude token on a host that has none. A token the application has replaced (renewed from a client) SHALL survive later runs of the role.

#### Scenario: Deploy after a renewal
- **WHEN** the role runs after the token was renewed from the phone
- **THEN** the renewed token stays in use
