# Add an agent worker on carcosa

## Why

Agentic coding work should run on hardware this repository controls rather than inside a GitHub-hosted Actions job: a Claude Code session that changes, compiles, tests and opens a PR, started from GitHub and followed from a phone. `carcosa` has the headroom for it: Xeon E3-1275 v6 with 4 cores / 8 threads, 62 GiB RAM, 3.2 TB free and `/dev/kvm` on bare metal. It has no GPU, though, so the model stays at Anthropic on the claude.ai subscription, and only the build and test work runs on the host. A local open-weight model on `carcosa` was ruled out: CPU-only prompt processing over agent-sized contexts takes minutes per turn and would starve the production services.

`carcosa` is the production host, running mail, Nextcloud and DNS and holding the vault-decrypted secrets of every role. The repositories are public. So the worker is built on the assumption that the agent's input (an issue body) is hostile and the agent itself is compromised.

The worker's application lives in its own repository, `drehtuer/agent-worker`, because this repository is Ansible configuration only. That covers the dispatcher, the session server on the Agent SDK, the client command for the phone app, and the event format. This change deploys a pinned release of it and owns everything that confines it.

## What Changes

- New role `agent_worker` and `playbooks/agent_worker.yml`, added to the staged `site-*.yml` playbooks after `http` and `users`.
- **Application from a release:** `agent_worker.app.version` + `sha256`, a `.pyz` from `drehtuer/agent-worker`'s GitHub Releases, installed under `/opt/agent-worker/<version>` behind a `current` symlink and bumped by Renovate. `/etc/agent-worker/config.toml` is rendered from the inventory. The interface the role relies on (entry points, config, files, launcher) is a versioned contract written down in `design.md` and in that repository.
- **Trigger:** a signed GitHub webhook. nginx serves `agent.<domain>` for every served domain and proxies one path to the `webhook` daemon on loopback. Its hook file, rendered here, accepts a delivery only under four conditions:
  - its `X-Hub-Signature-256` HMAC verifies
  - it is an `issues` `labeled` event with the trigger label
  - the sender is in `allowed_senders`
  - the repository is listed

  Only then does it run the application's `enqueue`.
- **Confinement, owned by the role:** a guest launcher script runs one KVM guest at a time.
  - Each guest is a fresh qcow2 overlay on a golden image the role builds from pinned inputs: cloud image, packages, Claude Code, the Agent SDK and the application release.
  - Size is capped, and `job_timeout` is enforced by the launcher whatever the application does.
  - The overlay is deleted on every exit.
  - The network is QEMU user-mode with `restrict=on`. The only way out is a per-job `squid` on loopback, started from a per-repository config the role renders: `api.anthropic.com` plus that repository's `egress`, `CONNECT` to 443 only and HTTP to 80 only.
  - No firewall change. The packaged `squid.service` is masked.
- **Accounts:**
  - `agent-hook` runs the webhook daemon.
  - `agent-worker` runs the dispatcher with `/dev/kvm` through `SupplementaryGroups=kvm`.
  - `agent-attach` is the SSH account for the phone app: a `users` entry whose key carries `restrict,pty`, `from=` the WireGuard ranges, and the application's `attach` as its forced command.

  Files are shared through default ACLs, not group membership.
- **Credentials:** the webhook secret, the GitHub App key and the initial Claude subscription token are vault-encrypted per environment and deployed `0600`. The token is seeded only (`force: false`), so a renewal from the phone survives later deploys. Nothing secret goes into the golden image. A pinned Claude Code on the host serves the application's `renew-token`.
- **GitHub guards:**
  - The App has no `workflows` permission and is no ruleset bypass actor.
  - In each listed repository, every CI job that reads a secret runs for the App's PRs only after approval through a protected `ci-secrets` environment. In `ansible-drehtuer` that is `sonar.yml`'s scan, which holds `SONAR_TOKEN` while it reads the PR's files. `test.yml` and `lint.yml` use only a placeholder vault password, and `claude-review.yml` skips bot-authored PRs. Without the gate, an agent commit would reach that token unreviewed.

## Capabilities

### New Capabilities

- `agent-worker`: what the host guarantees around the application:
  - the release it installs
  - the webhook trigger and its acceptance rules
  - the disposable guest, its limits and its egress
  - the golden image
  - the restricted client account
  - where each credential lives
  - the GitHub-side guards

  The application's own behaviour (session server, event stream, client verbs, dispatch flow) is specified in `drehtuer/agent-worker`.

### Modified Capabilities

- `users`: an `authorized_keys` entry may carry `key_options`, so the restricted `agent-attach` key is still managed, exclusively, by the role that owns all keys.

## Impact

- **New:** `roles/agent_worker/`:
  - defaults, `meta/argument_specs.yml`, tasks, handlers
  - units; the hook file; the per-repository squid configs; the nginx vhost; the guest's cloud-init; `config.toml`
  - the `agent-guest` launcher script
  - a molecule scenario

  Also `playbooks/agent_worker.yml`, `inventories/group_vars/{production,testlab}/agent_worker.yml`, and the `inventories/test/` copy. No application code.
- **Changed elsewhere in the repo:**
  - `roles/users`: `key_options`.
  - The `agent-attach` account and key in the users inventory.
  - `agent` in `http.letsencrypt.subdomains` (`host_vars/carcosa/http.yml`).
  - A CNAME for `agent` in both zones in `nsd.zones`.
  - `.github/workflows/sonar.yml`: the environment gate.
  - `.github/renovate.json5`: the cloud image, the application release, Claude Code and `claude-agent-sdk`.
- **Ordering:** `drehtuer/agent-worker` needs a first release before the role can deploy. The zone change is deployed (`playbooks/nsd.yml`) and resolves for both domains before `http` runs with the new subdomain. Otherwise certbot's HTTP-01 challenge fails and takes the whole certificate with it.
- **Outside this repository:**
  - The new `drehtuer/agent-worker` repository.
  - A GitHub App with contents, pull requests and issues read/write, metadata read, no `workflows`, and the `issues` webhook event, installed on exactly the listed repositories.
  - The `agent` label and the `ci-secrets` environment per repository, through `ansible-github` where it manages the settings.
  - The Android app, a separate project.
- **Packages,** all from the Ubuntu 26.04 archive: `webhook`, `squid`, `qemu-system-x86`, `qemu-utils`, `cloud-image-utils`, `socat`, `gitleaks`, `python3-jwt`.
- **Host load:** one guest at a time, capped at 4 vCPUs and 16 GiB, with low `CPUWeight` and `IOWeight`.
- **Verified on:** `yuggoth` first (with `accel: tcg`, since nested KVM is unlikely there), then `carcosa`. No maintenance window: nothing existing restarts except nginx's reload and `users` adding an account.
- **Docs:** a new `doc/AGENT.adoc`, included from `README.adoc`. It covers the deployment: inventory keys, the contract version, connecting to the tunnel address, and rotating each credential. It links to the application repository for usage and the event format.
