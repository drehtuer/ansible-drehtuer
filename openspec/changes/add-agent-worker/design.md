# Design: agent worker on carcosa

## Context

See `proposal.md` for why. What shapes the approach:

- **This repository is Ansible configuration only.** The worker's application lives in its own repository (`agent-worker`, to be created on Forgejo): the dispatcher, the session server in the guest, the client command and the event format. This role installs a pinned release of it, renders its configuration, and owns everything that confines it. That is the same split as Prometheus: an upstream release, verified and configured here.
- `carcosa` is bare metal with `/dev/kvm`, 8 threads and 62 GiB RAM, shared with mail, Nextcloud, DNS, Forgejo and Valheim. Ubuntu 26.04 ships every host package needed: `webhook` 2.8, `squid` 7.7, `qemu-system-x86` 10.2, `qemu-utils`, `cloud-image-utils`, `socat`, `gitleaks` 8.16.
- Forgejo is reachable only through the WireGuard tunnel and has no strangers' accounts, so an issue is normally the owner's own text. The agent still reads text nobody here wrote (dependencies, documentation, build output), so it is treated as compromised from the start. The application is our own code and trusted; **the confinement must not depend on it being correct**. That is why the guest launcher, the egress lists and the account restrictions belong to this role.
- Forgejo runs on the same host, so its webhook and the worker's API calls stay on it.
- Existing patterns: a pinned upstream artefact verified by sha256 and bumped by Renovate (`monitoring.prometheus`), and a QEMU guest on a qcow2 overlay (`.claude/skills/testlab/vm.sh`).
- `roles/users` is the only writer of group membership and of `authorized_keys`. `roles/firewall` owns every persistent rule. `sshd_config` has no `AllowGroups`.
- `add-forgejo-runners` gives `carcosa` runners with the labels `build` and `claude`. Their jobs are containers without `/dev/kvm`. The `claude` label stays useful for short jobs that only read a pull request, such as the review; writing code is this worker's task.

## Goals / Non-Goals

**Goals:**

- The host runs the worker so that nothing the agent does can reach production data, credentials or the default branch, whatever the application does.
- The worker can be rebuilt from this repository, the application's release, the vault values and what ansible-forgejo creates.

**Non-Goals:**

- **The application's own design and code**: the session server on the Agent SDK, event format v1, the `list`/`stream`/`shell`/`set-token`/`renew-token` verbs, the dispatch flow (clone, bundle, scan, push, PR, issue comments), session lifetime and idle handling. All of it moves to `agent-worker`, seeded from the design worked out for this change (summarised under "What the application provides").
- The Android app, a separate project consuming the application's event format.
- Push notifications, parking waiting sessions, local models and image generation. These are follow-up changes, partly in the application repository, partly here: split-tunnel WireGuard peers and the home power-on path.
- Several jobs at once. The host has 4 cores to share with production.
- Deploying anything from the guest. It never sees the vault password.
- Backing up the run directories or the golden image.

## Decisions

### The contract between role and application

The role depends on exactly this, and the application repository documents it as its deployment contract, versioned (`contract: 1`) so that a breaking change is visible in the release notes before Renovate's bump is merged:

- **Release asset:** `agent-worker-<version>.pyz` on the repository's releases, a zipapp that needs only the standard library on the host. In the guest it also imports `claude-agent-sdk`, installed there separately. Pinned here as `agent_worker.app.version` + `sha256`, and bumped by Renovate (datasource `forgejo-releases`, or `github-releases` if the releases are published on the mirror). The role installs it to `/opt/agent-worker/<version>/` behind an `/opt/agent-worker/current` symlink, like Prometheus.
- **Entry points** (subcommands):
  - `enqueue`: the webhook daemon's command
  - `dispatch`: `agent-worker.service`; runs one job per assignment of `agent` (see the trigger below)
  - `attach`: the `agent-attach` forced command
  - `session-server`: run in the guest
- **Configuration:** `/etc/agent-worker/config.toml`, rendered by the role. It holds the repository keys with their `instructions`, Forgejo's URL, `idle_timeout`, paths, and the launcher's path. Secrets are referenced by path, never inlined.
- **Files the role owns:**
  - `/etc/agent-worker/secrets/{forgejo-token,webhook-secret}` (`0600`)
  - `/var/lib/agent-worker/token/current` (seeded once)
  - the spool, `sessions/` and `runs/` directories with their ACLs
- **The launcher:** `/usr/local/libexec/agent-guest start <job-id> <repo-key>` and `stop <job-id>`. The application asks for a guest for a repository key. It does not choose the QEMU arguments or the egress list.

### Trigger: assigning the issue to `agent`

Assigning an issue to the account `agent` starts a job. Forgejo posts a signed webhook to the archive's `webhook` daemon (adnanh/webhook) on the same host. The hook file, rendered by the role, expresses every acceptance rule declaratively: `payload-hmac-sha256` on `X-Hub-Signature-256`, then `X-Forgejo-Event == issues`, `action == assigned`, `issue.assignee.login == agent`, `repository.full_name` against the list, and `sender.login` against `allowed_senders`, each as a `match` rule under one `and`. Only a delivery that passes runs `agent-worker enqueue` with the repository and issue number. Keeping the acceptance rules in the role's hook file means a bug in the application cannot widen who may start a job.

**Measured on the lab (Forgejo 15.0.15):**

- **A label cannot be the trigger.** Every label change sends `label_updated` with the issue's current labels and no hint which one changed. On an issue that carries the trigger label, any later label change looks the same as adding it and would start the agent again.
- Assigning sends `assigned` with the account in `issue.assignee`. Renaming the issue, labelling it and unassigning it send other actions. `issue.assignee` is the first assignee, so an issue assigned to someone else first does not start a job: assign it to `agent` alone.
- Adding a second assignee sends `assigned` once more, with `agent` still first. While a job for the issue is queued or running, that changes nothing: the spool file is named after repository and issue, not after the delivery. After the job it would start another one, and the payload cannot tell the two apart.
- The issue's timeline can (`GET /repos/{owner}/{repo}/issues/{index}/timeline`): each `assignees` entry names the account that was assigned or removed, and when. The token of `agent` can read it. So before it starts a guest, the dispatcher looks up when `agent` was last assigned and drops the job if it has already run one for that assignment. **One assignment is one job.** The hook file still decides who may start a job; this check can only drop one.
- The signature is in `X-Forgejo-Signature` and, prefixed with `sha256=`, in `X-Hub-Signature-256`. Both verify against the raw body.
- `agent` has read access only and cannot assign an issue, so it cannot start itself.

At the end the application cannot unassign itself either. To run an issue again, the owner removes `agent` and assigns it again, which is a new entry in the timeline.

**The delivery never leaves the host.** By default Forgejo refuses to call a private address ("webhook can only call allowed HTTP servers"). The role `forgejo` gets the setting for it (`[webhook] ALLOWED_HOST_LIST`). Allowing all of loopback would let anyone who can create a webhook reach Prometheus and every other service on `127.0.0.1` through Forgejo, and read the answers in the delivery log. `agent` administers its own fork, so its token can create one. Therefore the daemon listens on `127.0.0.9:9000`, an address nothing else is bound to, and Forgejo may call `127.0.0.9/32` only.

That keeps Forgejo away from everything bound to `127.0.0.1`: PostgreSQL, Redis, Prometheus, Grafana, Artifact Keeper, Forgejo itself. Services that listen on every address answer on `127.0.0.9` as well: nginx, Postfix, Dovecot and sshd. Those are reachable from the internet anyway, so a webhook gains nothing there, and nginx's catch-all server refuses a request that names no vhost. The one that is not public is the job cache of the Forgejo runner (`add-forgejo-runners`), which offers no setting for its address. Every job on the runner can reach it already, so a webhook adds nothing new. A webhook that does name one, for example `status.<domain>`, still resolves to an address that is not on the list. The rule to keep is that no other service meant for the host alone listens on every address.

The setting replaces Forgejo's default (`external`), so webhooks to public hosts are refused as well. That is intended: nothing here uses one. If one is needed later, the value becomes `external,127.0.0.9/32`.

Alternatives considered:
- *A label*, see above.
- *Polling Forgejo's API from a timer.* It needs no daemon, no secret and no setting in Forgejo. But the check of who assigned the issue would move into the application, and a job would start up to a minute later.
- *A Forgejo Actions workflow that starts the worker.* The job would need a way from its container to the host, which `add-forgejo-runners` exists to prevent.

### Units and accounts

- `agent-worker.path` watches the spool (`DirectoryNotEmpty=`) and starts `agent-worker.service`, a oneshot running `agent-worker dispatch` as `agent-worker`. It has `SupplementaryGroups=kvm`, `CPUWeight=20`, `IOWeight=20`, `ProtectSystem=strict`, `ProtectHome=yes`, `PrivateTmp=yes`, `NoNewPrivileges=yes`, and `ReadWritePaths=` for its own directories. `ExecStopPost=` runs `agent-guest stop --all`, so a crashed dispatcher leaves no guest or overlay behind. A non-zero exit fails the unit, and `SystemdUnitFailed` fires.
- `webhook.service` (override of the packaged unit) runs as `agent-hook` on `127.0.0.9`, with the same sandboxing.
- `agent-hook` holds only the webhook secret and can only write the spool. `agent-worker` holds the Forgejo token and the Claude token. `agent-attach` is a `users.users` entry whose key in `users.authorized_keys` carries `key_options` (the `users` delta): `restrict,pty,from="10.7.0.0/24,fd9c:a40e:a2a8::/64",command="/opt/agent-worker/current/agent-worker attach"`. It holds nothing at rest: the one credential it handles, a Claude token from `renew-token` (see Credentials), it passes into `token/incoming/` and does not keep.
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

The launcher starts squid per job as `agent-worker` with the config for the requested key. A key without a config fails the start. A build config with a broader list serves the golden-image build only: the Ubuntu archive, PyPI, `downloads.claude.ai`, `storage.googleapis.com` and the host of the application's release. The packaged `squid.service` is stopped and masked, because its default listens on 3128 on every address.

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

The role deploys the webhook secret (to `agent-hook`) and the Forgejo token (to `agent-worker`), `0600`, `no_log`.

The Forgejo token belongs to `agent`, has the scopes `write:repository` and `write:issue`, and is limited to the listed repositories and their forks. Measured on the lab: such a token gets 404 for any other private repository, even one where the account has write access, 403 for the account itself, and cannot delete the fork. Repositories are private by default (`DEFAULT_PRIVATE`). A public one stays readable, and open to new issues. Unlike a GitHub App's token it does not expire, so it is replaced by hand (`doc/AGENT.adoc`). The Claude token is written to `token/current` with `force: false`: the vault seeds it, and the application's `set-token`/`renew-token` replaces it through `token/incoming/`. A deploy never reverts a renewal. Nothing secret goes into the golden image or the seed ISO; the application passes the token to the guest's tmpfs at run time.

For `renew-token`, the role also installs a pinned Claude Code on the host under `/opt/agent-worker/claude/<version>/`. It is used only by that verb, as `agent-attach` with a throwaway `HOME`, and reaches the login hosts through the host's open OUTPUT.

### The agent works from a fork

`agent` gets read access to each listed repository. It pushes `agent/<issue>-<slug>` to its own fork and opens the pull request from there.

**Measured on the lab:** with read access, `agent` could fork a private repository, push a branch that adds a workflow file to the fork, open the pull request and comment on the issue. Its push to the repository itself was rejected, and so was its attempt to merge. The pull request's workflow run was created blocked (`need_approval`). `add-forgejo` had already measured that an approved run from a fork gets no secret.

So Forgejo replaces the whole GitHub-side guard of the earlier plan: nothing the agent wrote runs on the runner before the owner has looked at it, and no secret is there when it does.

**One condition: the runners serve only the owner's repositories.** `agent` owns its fork and can switch Actions on there. On the lab, a workflow it pushed to the fork then ran on the `build` runner at once, with no approval, because that runner was registered for the whole instance. Registered for the owner, it left the job queued. `move-ci-to-forgejo` task 3.1 changes that, and the account is created only afterwards.

`move-ci-to-forgejo` planned write access for `agent`, a branch rule for `agent/*` and protected file patterns. It now plans the fork as well (its task 3.0). The catch-all rule stays, because the job token and `renovate` still need it.

What the fork does not do:
- **The approval is only as good as the look at the diff.** A changed workflow file is part of the pull request and runs as changed. No check in the repository can be relied on there, since the pull request can change it. The Claude review can: it runs from ansible-forgejo and names changed gate files first. The owner looks at `.forgejo/` first, and approves with "Approve once". "Approve always" would trust the account for good.
- **CI starts later than on a branch in the repository,** because it waits for the owner. Accepted: the guest has already run the tests. "Approve once" covers only the runs waiting at that moment, so every later push waits again (measured).

### What the application provides (hand-off to `agent-worker`)

Worked out while planning this change, and to be carried into that repository's own specs:

- **Session server** in the guest on the Python Agent SDK (`ClaudeSDKClient`, streaming input):
  - It authenticates through `CLAUDE_CODE_OAUTH_TOKEN` from a tmpfs file.
  - `can_use_tool` allows every tool and routes `AskUserQuestion` to the user. A no-op `PreToolUse` hook is the SDK's documented Python workaround that keeps the stream open.
  - An in-process `finish_job` tool marks the job done.
- **Event format v1** as numbered JSON lines (`assistant`, `tool`, `question`, `state`, `result`, `done`; input `answer`, `message`), logged by the host in `sessions/<name>/events.jsonl` so a client replays from any sequence number.
- **`attach` verbs**: `list`, `stream <session> [<seq>]`, `shell <session>`, `set-token`, `renew-token`. Arguments are parsed with `shlex` and never passed to a shell.
- **Dispatch**: clone with the token out of `.git/config`, bundle in and out, ancestry check, `gitleaks` plus a fixed-string scan for the known secrets, push of `agent/<issue>-<slug>` to the fork, pull request, and issue comments at start, on each wait (without the question's text), and at the end. Endings are done, agent exit, `idle_timeout` and the launcher's `job_timeout`.

## Risks / Trade-offs

- **Contract drift between role and application.** A release that changes an entry point, the config schema or the launcher interface breaks the deployment. → The contract is versioned in the application repository, Renovate bumps arrive as PRs here, and the lab deploy (task 8.1) is the gate before production.
- **Subscription token with the Agent SDK is not documented.** The SDK documents API keys, and its policy forbids third-party products from offering claude.ai login. This is the owner's own token, for personal self-hosted use. → The application's first spike confirms it works. If it stops working, an `ANTHROPIC_API_KEY` goes in the same slot.
- **The Claude token is inside a guest that is assumed compromised.** → It lives on tmpfs in a destroyed guest. Egress is limited to the API and the repository's registries, the application scans commits for it, and it can be replaced from the phone.
- **The application is trusted with both tokens.** → It is our code, reviewed in its own repository, and runs sandboxed as an unprivileged account. The confinement of the *agent* does not rely on it.
- **Package registries are an exfiltration and supply-chain path.** → Accepted. Uploading needs credentials the guest lacks, and everything arrives as a reviewed PR. Keep `egress` minimal.
- **Tools that ignore the proxy environment fail closed.** → Configure them in the golden image, never widen the network.
- **Nested virtualisation in the lab.** → `accel: tcg` on `yuggoth`: slow, but it proves the units, launcher, proxy, restriction and cleanup.
- **Load on production.** → One guest, capped, with `CPUWeight=20`. The existing load and memory alerts show it if a cap is wrong.
- **The Forgejo token does not expire.** → It is limited to the listed repositories and their forks, cannot change a repository itself, and stays on the host.
- **A Forgejo update changes the webhook or the fork behaviour.** → Task 8.1 tests both, and the version is pinned. The hook file drops what it does not recognise, so a changed payload stops jobs instead of starting them.
- **Forgejo is down when the worker finishes.** → Both run on the same host. The application retries and keeps the bundle in the run directory.

## Migration Plan

1. Create the `agent-worker` repository, implement the application against the contract above, and publish a first release with a `.pyz` and its sha256.
2. `forgejo`: deploy the webhook setting. Forgejo restarts once.
3. ansible-forgejo: create `agent`, its read access, forks and token, and the webhook per listed repository (a scratch repository on the lab first). Run `claude setup-token` once per environment.
4. `users`: deploy `key_options`, then the `agent-attach` account and key.
5. `agent_worker`: deploy to the lab (TCG), then `carcosa`. The first run builds the golden image.
6. Assign an issue to `agent`.

Rollback: `systemctl disable --now agent-worker.path webhook`, remove the webhooks and the `agent-attach` entry, and suspend the account `agent`. Nothing else depends on the worker.

## Open Questions

- How often to rebuild the golden image for security updates when no input changed: a monthly timer, or only `unattended-upgrades` in the provisioning boot.
- Whether guests fetch packages through Artifact Keeper (`add-artifact-keeper`) instead of the registries. It would shorten every `egress` list to one name. But the proxy sees only the name in `CONNECT`, and every vhost shares that address, so a guest allowed to reach `artifacts.<domain>` could also reach Forgejo's sign-in page and the other vhosts. The lists name the registries until that is settled.
