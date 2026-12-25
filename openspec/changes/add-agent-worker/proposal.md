# Add an agent worker on carcosa

## Why

Agentic coding work should run on hardware this repository controls: a Claude Code session that changes, compiles, tests and opens a pull request, started from Forgejo and followed from a phone. `carcosa` has the headroom for it: Xeon E3-1275 v6 with 4 cores / 8 threads, 62 GiB RAM, 3.2 TB free and `/dev/kvm` on bare metal. It has no GPU, though, so the model stays at Anthropic on the claude.ai subscription, and only the build and test work runs on the host. A local open-weight model on `carcosa` was ruled out: CPU-only prompt processing over agent-sized contexts takes minutes per turn and would starve the production services.

`carcosa` is the production host, running mail, Nextcloud, DNS and Forgejo itself, and holding the vault-decrypted secrets of every role. An agent reads text nobody here wrote: dependencies, their documentation, build output, upstream changelogs. So the worker is built on the assumption that the agent is compromised.

The first version of this plan started from GitHub. The repositories are moving to Forgejo on the same host, which makes the trigger simpler: it never leaves the host, so there is no public endpoint, no DNS name and no GitHub App.

A Forgejo runner is not enough for this work. Its jobs run in containers on the host's kernel, are bounded by a job timeout, have open egress and cannot wait hours for an answer from a phone. The worker gives each task a virtual machine of its own.

The worker's application lives in its own repository, `agent-worker`, because this repository is Ansible configuration only. That covers the dispatcher, the session server on the Agent SDK, the client command for the phone app, and the event format. This change deploys a pinned release of it and owns everything that confines it.

## What Changes

- New role `agent_worker` and `playbooks/agent_worker.yml`, added to the staged `site-*.yml` playbooks after `forgejo` and `users`.
- **Application from a release:** `agent_worker.app.version` + `sha256`, a `.pyz` from the `agent-worker` releases, installed under `/opt/agent-worker/<version>` behind a `current` symlink and bumped by Renovate. `/etc/agent-worker/config.toml` is rendered from the inventory. The interface the role relies on (entry points, config, files, launcher) is a versioned contract written down in `design.md` and in that repository.
- **Trigger:** assigning an issue to the Forgejo account `agent`. Forgejo sends a signed webhook to the `webhook` daemon on a loopback address of its own. Its hook file, rendered here, accepts a delivery only under four conditions:
  - its HMAC signature verifies
  - it is an `issues` event with the action `assigned` and `agent` as the assignee
  - the sender is in `allowed_senders`
  - the repository is listed

  Only then does it run the application's `enqueue`.
- **Confinement, owned by the role:** a guest launcher script runs one KVM guest at a time.
  - Each guest is a fresh qcow2 overlay on a golden image the role builds from pinned inputs: cloud image, packages, Claude Code, the Agent SDK and the application release.
  - Size is capped, and `job_timeout` is enforced by the launcher whatever the application does.
  - The overlay is deleted on every exit.
  - The network is QEMU user-mode with `restrict=on`. The only way out is a per-job `squid` on loopback, started from a per-repository config the role renders: `api.anthropic.com` plus that repository's `egress`, `CONNECT` to 443 only and HTTP to 80 only.
  - No firewall change. The packaged `squid.service` is masked.
- **Accounts on the host:**
  - `agent-hook` runs the webhook daemon.
  - `agent-worker` runs the dispatcher with `/dev/kvm` through `SupplementaryGroups=kvm`.
  - `agent-attach` is the SSH account for the phone app: a `users` entry whose key carries `restrict,pty`, `from=` the WireGuard ranges, and the application's `attach` as its forced command.

  Files are shared through default ACLs, not group membership.
- **The agent works from a fork.** The Forgejo account `agent` has read access to a listed repository and pushes to its own fork. Its pull request therefore starts no CI until the owner approves the run, and an approved run gets no secret. The account cannot push to the repository, merge or assign issues there.
- **Credentials:** the webhook secret, the Forgejo token of `agent` and the initial Claude subscription token are vault-encrypted per environment and deployed `0600`. The Forgejo token is limited to the listed repositories and their forks, and stays on the host. The Claude token is seeded only (`force: false`), so a renewal from the phone survives later deploys. Nothing secret goes into the golden image. A pinned Claude Code on the host serves the application's `renew-token`.
- **Forgejo may send webhooks to that one address only.** By default it refuses private addresses and allows public ones; afterwards it refuses public ones too, which nothing here uses.

## Capabilities

### New Capabilities

- `agent-worker`: what the host guarantees around the application:
  - the release it installs
  - the webhook trigger and its acceptance rules
  - the disposable guest, its limits and its egress
  - the golden image
  - the restricted client account
  - where each credential lives
  - what the agent's Forgejo account can reach

  The application's own behaviour (session server, event stream, client verbs, dispatch flow) is specified in the `agent-worker` repository.

### Modified Capabilities

- `forgejo`: the addresses Forgejo may deliver webhooks to are configured, and limited to what is listed.
- `users`: an `authorized_keys` entry may carry `key_options`, so the restricted `agent-attach` key is still managed, exclusively, by the role that owns all keys.

## Impact

- **New:** `roles/agent_worker/`:
  - defaults, `meta/argument_specs.yml`, tasks, handlers
  - units; the hook file; the per-repository squid configs; the guest's cloud-init; `config.toml`
  - the `agent-guest` launcher script
  - a molecule scenario

  Also `playbooks/agent_worker.yml`, `inventories/group_vars/{production,testlab}/agent_worker.yml`, and the `inventories/test/` copy. No application code.
- **Changed elsewhere in the repo:**
  - `roles/forgejo`: `[webhook] ALLOWED_HOST_LIST`. Deploying it restarts Forgejo once.
  - `roles/users`: `key_options`.
  - The `agent-attach` account and key in the users inventory.
  - `.github/renovate.json5`: the cloud image, the application release, Claude Code and `claude-agent-sdk`.
- **Depends on** the live Forgejo. It does not need the runner: only the CI of the agent's pull requests does (`move-ci-to-forgejo`).
- **Affects `move-ci-to-forgejo`,** which plans agent tasks as workflows and lets `agent` push `agent/*` branches in the repository itself. For the agent on `carcosa`, this change replaces both. See `design.md`, "The agent works from a fork".
- **Outside this repository:**
  - The new `agent-worker` repository. It needs a first release before the role can deploy.
  - In ansible-forgejo: the account `agent` with read access to each listed repository, its forks, its token, and the webhook per repository.
  - The Android app, a separate project.
- **Packages,** all from the Ubuntu 26.04 archive: `webhook`, `squid`, `qemu-system-x86`, `qemu-utils`, `cloud-image-utils`, `socat`, `gitleaks`.
- **Host load:** one guest at a time, capped at 4 vCPUs and 16 GiB, with low `CPUWeight` and `IOWeight`.
- **Verified on:** the lab first (with `accel: tcg`, since nested KVM is unlikely there), then `carcosa`. No maintenance window.
- **Docs:** a new `doc/AGENT.adoc`, included from `README.adoc`. It covers the deployment: inventory keys, the contract version, connecting to the tunnel address, and rotating each credential. It links to the application repository for usage and the event format.
