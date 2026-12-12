# Design: agent worker on carcosa

## Context

See `proposal.md` for why. What shapes the approach:

- **This repository is Ansible configuration only.** The worker's application lives in its own repository (`drehtuer/agent-worker`, to be created): the dispatcher, the session server in the guest, the client command and the event format. This role installs a pinned release of it, renders its configuration, and owns everything that confines it. That is the same split as Prometheus: an upstream release, verified and configured here.
- `carcosa` is bare metal with `/dev/kvm`, 8 threads and 62 GiB RAM, shared with mail, Nextcloud, DNS and Valheim. Ubuntu 26.04 ships every host package needed: `webhook` 2.8, `squid` 7.7, `qemu-system-x86` 10.2, `qemu-utils`, `cloud-image-utils`, `socat`, `gitleaks` 8.16, `python3-jwt`.
- The repositories are public, and an issue body is the agent's prompt, so the agent is treated as compromised from the start. The application is our own code and trusted; **the confinement must not depend on it being correct**. That is why the guest launcher, the egress lists and the account restrictions belong to this role.
- Existing patterns: a loopback service behind an nginx vhost per served domain (`fail2ban_ui`, `valheim`), a pinned upstream artefact verified by sha256 and bumped by Renovate (`monitoring.prometheus`), and a QEMU guest on a qcow2 overlay (`.claude/skills/testlab/vm.sh`).
- `roles/users` is the only writer of group membership and of `authorized_keys`. `roles/firewall` owns every persistent rule. `sshd_config` has no `AllowGroups`.
- In `ansible-drehtuer`, one workflow hands a secret to a job on a same-repository PR: `sonar.yml`'s scan gets `SONAR_TOKEN` while it reads the PR's files, its scanner configuration included. `test.yml` and `lint.yml` write only a placeholder vault password. `claude-review.yml` uses a Claude token but skips PRs whose author is a bot, so it never runs for the App's PRs.

## Goals / Non-Goals

**Goals:**

- The host runs the worker so that nothing the agent does can reach production data, credentials or the default branch, whatever the application does.
- The worker can be rebuilt from this repository, the application's release, the vault values and the GitHub App.

**Non-Goals:**

- **The application's own design and code**: the session server on the Agent SDK, event format v1, the `list`/`stream`/`shell`/`set-token`/`renew-token` verbs, the dispatch flow (clone, bundle, scan, push, PR, issue comments), session lifetime and idle handling. All of it moves to `drehtuer/agent-worker`, seeded from the design worked out for this change (summarised under "What the application provides").
- The Android app, a separate project consuming the application's event format.
- Push notifications, parking waiting sessions, local models and image generation. These are follow-up changes, partly in the application repository, partly here: split-tunnel WireGuard peers and the home power-on path.
- Several jobs at once. The host has 4 cores to share with production.
- Deploying anything from the guest. It never sees the vault password.
- Backing up the run directories or the golden image.

## Decisions

### The contract between role and application

The role depends on exactly this, and the application repository documents it as its deployment contract, versioned (`contract: 1`) so that a breaking change is visible in the release notes before Renovate's bump is merged:

- **Release asset:** `agent-worker-<version>.pyz` on the repository's GitHub Releases, a zipapp that needs only the standard library plus `python3-jwt` on the host. In the guest it also imports `claude-agent-sdk`, installed there separately. Pinned here as `agent_worker.app.version` + `sha256`, and bumped by Renovate's `github-releases` datasource. The role installs it to `/opt/agent-worker/<version>/` behind an `/opt/agent-worker/current` symlink, like Prometheus.
- **Entry points** (subcommands):
  - `enqueue`: the webhook daemon's command
  - `dispatch`: `agent-worker.service`
  - `attach`: the `agent-attach` forced command
  - `session-server`: run in the guest
- **Configuration:** `/etc/agent-worker/config.toml`, rendered by the role. It holds the repository keys with their `instructions`, the App id, `idle_timeout`, paths, and the launcher's path. Secrets are referenced by path, never inlined.
- **Files the role owns:**
  - `/etc/agent-worker/secrets/{app-key.pem,webhook-secret}` (`0600`)
  - `/var/lib/agent-worker/token/current` (seeded once)
  - the spool, `sessions/` and `runs/` directories with their ACLs
- **The launcher:** `/usr/local/libexec/agent-guest start <job-id> <repo-key>` and `stop <job-id>`. The application asks for a guest for a repository key. It does not choose the QEMU arguments or the egress list.

### Trigger: signed webhook into the `webhook` daemon

The trigger is a webhook, chosen over a self-hosted Actions runner (which a fork PR on a public repository can try to target) and over polling. The receiver is the archive's `webhook` (adnanh/webhook). Its hook file, rendered by the role, expresses every acceptance rule declaratively: `payload-hmac-sha256` on `X-Hub-Signature-256`, then `X-GitHub-Event == issues`, `action == labeled`, `label.name`, `repository.full_name` against the list, and `sender.login` against `allowed_senders`, each as a `match` rule under one `and`. Only a delivery that passes runs `agent-worker enqueue` with the delivery id, repository and issue number. That command writes one spool file named after the delivery id, so a redelivery is a no-op. Keeping the acceptance rules in the role's hook file means a bug in the application cannot widen who may start a job.

The daemon listens on `127.0.0.1:9000`. nginx serves `agent.<domain>` for every served domain, proxies `location = /<webhook.path>` only, returns 404 elsewhere, caps the body at `client_max_body_size 1m` and applies `limit_req`. There is no IP allow-list of GitHub's hook ranges: the HMAC is the gate.

### Units and accounts

- `agent-worker.path` watches the spool (`DirectoryNotEmpty=`) and starts `agent-worker.service`, a oneshot running `agent-worker dispatch` as `agent-worker`. It has `SupplementaryGroups=kvm`, `CPUWeight=20`, `IOWeight=20`, `ProtectSystem=strict`, `ProtectHome=yes`, `PrivateTmp=yes`, `NoNewPrivileges=yes`, and `ReadWritePaths=` for its own directories. `ExecStopPost=` runs `agent-guest stop --all`, so a crashed dispatcher leaves no guest or overlay behind. A non-zero exit fails the unit, and `SystemdUnitFailed` fires.
- `webhook.service` (override of the packaged unit) runs as `agent-hook` on loopback, with the same sandboxing.
- `agent-hook` holds only the webhook secret and can only write the spool. `agent-worker` holds the App key and the Claude token. `agent-attach` is a `users.users` entry whose key in `users.authorized_keys` carries `key_options` (the `users` delta): `restrict,pty,from="10.7.0.0/24,fd9c:a40e:a2a8::/64",command="/opt/agent-worker/current/agent-worker attach"`. It holds nothing at rest: the one credential it handles, a Claude token from `renew-token` (see Credentials), it passes into `token/incoming/` and does not keep.
- The accounts share files through POSIX default ACLs set by the role on `sessions/` and `token/incoming/`, not through group membership. `roles/users` stays the only writer of `/etc/group`, and no sudo rule is needed. Which account reads or writes which file is part of the contract.

### Guest launcher: confinement in the role

`agent-guest` is a role-templated shell script (`shellcheck`-clean). On `start` it:

1. takes an exclusive `flock`, so a second guest is refused
2. creates the overlay on the current golden image
3. writes a seed ISO with a per-job SSH key pair and a pinned host key, and hands the private key and port back to the caller
4. starts squid with `/etc/agent-worker/egress/<repo-key>.conf`, rendered by the role
5. starts QEMU with the fixed arguments below, under `timeout --kill-after=60 <job_timeout>`

On every exit path, `trap EXIT` and `stop` delete the overlay and stop squid.

QEMU: `-enable-kvm` (or `-accel tcg` in the lab), `-smp`/`-m` from `agent_worker.guest`, and `-netdev user,id=n0,restrict=on,hostfwd=tcp:127.0.0.1:<port>-:22,guestfwd=tcp:10.0.2.100:3128-cmd:socat - TCP:127.0.0.1:<proxy_port>`. With `restrict=on`, libslirp drops every guest connection except the `guestfwd` target. There is no tap, bridge, FORWARD rule or NAT, so `roles/firewall` and Docker's chains are untouched.

**Trap:** `guestfwd` with a chardev target (`-tcp:...`) carries a single connection for the guest's lifetime. The `cmd:` form spawns a process per connection and is required.

Alternatives considered: QEMU arguments built by the application (that would put the confinement in code this role does not own), libvirt (a daemon and XML for one VM), and a bridge with tap and firewall-managed FORWARD rules (root, plus a new firewall block).

### Egress: role-rendered squid configs per repository

For each repository key, the role renders `/etc/agent-worker/egress/<key>.conf`:

- `http_port 127.0.0.1:<proxy_port>`, `cache deny all`, logs to the run directory
- `dstdomain` = `api.anthropic.com` + `repositories[].egress`
- `CONNECT` only to 443, plain HTTP only to 80 (apt mirrors are HTTP and signature-checked)
- `deny all` last
- no TLS interception

The launcher starts squid per job as `agent-worker` with the config for the requested key. A key without a config fails the start. A build config with a broader list serves the golden-image build only: the Ubuntu archive, PyPI, `downloads.claude.ai`, `storage.googleapis.com` and the GitHub release host. The packaged `squid.service` is stopped and masked, because its default listens on 3128 on every address.

### Golden image

The image is the Ubuntu 26.04 cloud image, pinned by URL and sha256 with a Renovate custom manager, plus one provisioning boot through cloud-init. That boot installs:

- `agent_worker.guest.packages`
- Claude Code and `claude-agent-sdk` at pinned versions
- the application's `.pyz` (the same release as on the host, verified by the same checksum)
- the `agent` user and `/home/agent/work`
- proxy settings for the shell, apt and Docker
- `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`

The image name carries a hash of every input. A changed input builds a new image and removes the old one after success; unchanged inputs build nothing. Building runs from the role (a oneshot unit it starts and waits for), so a broken build fails the play and leaves `agent-image-build.service` failed.

### Credentials

The role deploys the webhook secret (to `agent-hook`) and the App key (to `agent-worker`), `0600`, `no_log`. The Claude token is written to `token/current` with `force: false`: the vault seeds it, and the application's `set-token`/`renew-token` replaces it through `token/incoming/`. A deploy never reverts a renewal. Nothing secret goes into the golden image or the seed ISO; the application passes the token to the guest's tmpfs at run time.

For `renew-token`, the role also installs a pinned Claude Code on the host under `/opt/agent-worker/claude/<version>/`. It is used only by that verb, as `agent-attach` with a throwaway `HOME`, and reaches the login hosts through the host's open OUTPUT.

### CI secrets wait for a human

A PR from a branch of the same repository gets `pull_request` workflows with the repository's secrets. An agent commit would otherwise reach a job holding a secret (here `sonar.yml`'s scan with `SONAR_TOKEN`) without a human looking first. So in every listed repository, each secret-reading job runs in a GitHub Environment `ci-secrets` with a required reviewer for PRs authored by the App's bot: `environment: ${{ github.event.pull_request.user.login == '<app>[bot]' && 'ci-secrets' || '' }}`. The App has no `workflows` permission and is no bypass actor. Alternatives considered: pushing to a fork (an App cannot own one), and skipping secret jobs for bot PRs (failures would surface after merge). `claude-review.yml` already skips bot PRs, for its own reasons; if agent PRs are to be reviewed, that skip is dropped and its job joins the gated ones.

### What the application provides (hand-off to `drehtuer/agent-worker`)

Worked out while planning this change, and to be carried into that repository's own specs:

- **Session server** in the guest on the Python Agent SDK (`ClaudeSDKClient`, streaming input):
  - It authenticates through `CLAUDE_CODE_OAUTH_TOKEN` from a tmpfs file.
  - `can_use_tool` allows every tool and routes `AskUserQuestion` to the user. A no-op `PreToolUse` hook is the SDK's documented Python workaround that keeps the stream open.
  - An in-process `finish_job` tool marks the job done.
- **Event format v1** as numbered JSON lines (`assistant`, `tool`, `question`, `state`, `result`, `done`; input `answer`, `message`), logged by the host in `sessions/<name>/events.jsonl` so a client replays from any sequence number.
- **`attach` verbs**: `list`, `stream <session> [<seq>]`, `shell <session>`, `set-token`, `renew-token`. Arguments are parsed with `shlex` and never passed to a shell.
- **Dispatch**: one-repository installation token, clone with the token out of `.git/config`, bundle in and out, ancestry check, `gitleaks` plus a fixed-string scan for the known secrets, push to `agent/<issue>-<slug>`, PR, and issue comments at start, on each wait (without the question's text), and at the end. Endings are done, agent exit, `idle_timeout` and the launcher's `job_timeout`.

## Risks / Trade-offs

- **Contract drift between role and application.** A release that changes an entry point, the config schema or the launcher interface breaks the deployment. → The contract is versioned in the application repository, Renovate bumps arrive as PRs here, and the lab deploy (task 9.1) is the gate before production.
- **Subscription token with the Agent SDK is not documented.** The SDK documents API keys, and its policy forbids third-party products from offering claude.ai login. This is the owner's own token, for personal self-hosted use. → The application's first spike confirms it works. If it stops working, an `ANTHROPIC_API_KEY` goes in the same slot.
- **The Claude token is inside a guest whose prompt is public text.** → It lives on tmpfs in a destroyed guest. Egress is limited to the API and the repository's registries, the application scans commits for it, and it can be replaced from the phone.
- **The application is trusted with the App key and the token.** → It is our code, reviewed in its own repository, and runs sandboxed as an unprivileged account. The confinement of the *agent* does not rely on it.
- **Package registries are an exfiltration and supply-chain path.** → Accepted. Uploading needs credentials the guest lacks, and everything arrives as a reviewed PR. Keep `egress` minimal.
- **Tools that ignore the proxy environment fail closed.** → Configure them in the golden image, never widen the network.
- **Nested virtualisation in the lab.** → `accel: tcg` on `yuggoth`: slow, but it proves the units, launcher, proxy, restriction and cleanup.
- **Load on production.** → One guest, capped, with `CPUWeight=20`. The existing load and memory alerts show it if a cap is wrong.
- **Webhook endpoint on the internet.** → Loopback daemon, one path, small body, rate limit, HMAC first, and the acceptance rules in the role.

## Migration Plan

1. Create `drehtuer/agent-worker`, implement the application against the contract above, and publish a first release with a `.pyz` and its sha256.
2. Create the GitHub App (a lab App on a scratch repository first), the `agent` label and the `ci-secrets` environment in each listed repository. Run `claude setup-token` once per environment.
3. `nsd`: add the `agent` CNAME in both zones, deploy, and wait until it resolves for both domains.
4. `http`: add `agent` to `letsencrypt.subdomains` and deploy.
5. `users`: deploy `key_options`, then the `agent-attach` account and key.
6. `agent_worker`: deploy to `yuggoth` (TCG), then `carcosa`. The first run builds the golden image.
7. Point the App's webhook at `https://agent.drehtuer.net/<path>` and send a ping.

Rollback: `systemctl disable --now agent-worker.path webhook`, remove the vhost and the `agent-attach` entry, and uninstall the App. Nothing else depends on the worker.

## Open Questions

- How often to rebuild the golden image for security updates when no input changed: a monthly timer, or only `unattended-upgrades` in the provisioning boot.
