# Tasks

## 1. Application repository (outside this repo; blocks group 5 onwards)

- [ ] 1.1 Create `drehtuer/agent-worker` and carry over the design from `design.md` ("The contract between role and application" and "What the application provides") as its own specs. Done when the repository holds the contract, version 1, as a document this role can point to.
- [ ] 1.2 Publish a first release there with `agent-worker-<version>.pyz` and its sha256, implementing `enqueue`, `dispatch`, `attach` and `session-server` against contract 1. Done when the release exists and its checksum matches the asset.

## 2. GitHub side

- [ ] 2.1 Create a lab GitHub App on a scratch repository, then the production App. Both get contents, pull requests and issues read/write, metadata read, **no** `workflows`, and the `issues` webhook event, and are installed on the listed repositories only. Done when `gh api /repos/<r>/installation` answers for each listed repository and for no other.
- [ ] 2.2 Create the `agent` label and a `ci-secrets` environment with the owner as required reviewer in each listed repository, through `ansible-github` where it manages the settings. Done when both exist.
- [ ] 2.3 Gate every secret-reading job behind `ci-secrets` for PRs authored by the App's bot. Here that is `sonar.yml`'s scan (`SONAR_TOKEN`); `test.yml` and `lint.yml` read no secret, and `claude-review.yml` already skips bot PRs. Check every other listed repository's workflows the same way. Run `invoke lint` (actionlint and zizmor). Done when a scratch PR from the bot shows the secret jobs waiting and the rest running.
- [ ] 2.4 Confirm the App is not a bypass actor of the `main` ruleset (`gh api repos/<r>/rulesets/<id>`).

## 3. DNS and certificate (ordering: zone first)

- [ ] 3.1 Add an `agent` CNAME to both zones in `inventories/host_vars/carcosa/nsd.yml`, run `invoke lint`, and deploy `playbooks/nsd.yml` to `production`. Done when `agent.drehtuer.net` and `agent.drehtuer.de` resolve from outside.
- [ ] 3.2 Add `agent` to `http.letsencrypt.subdomains` with a comment pointing at `roles/agent_worker`, and deploy `playbooks/http.yml`. Done when the served certificate lists both names.

## 4. Restricted keys in `users`

- [ ] 4.1 Add optional `key_options` to `users.authorized_keys` (`meta/argument_specs.yml`, passed to `authorized_key`) and extend the role's molecule scenario. Done when an entry with options is written with them, a second run is idempotent, and entries without options are unchanged.
- [ ] 4.2 Add the `agent-attach` account (no password, `/bin/sh`) and its phone key with `restrict,pty,from="<WireGuard ranges>",command="/opt/agent-worker/current/agent-worker attach"` to the production users inventory, and a lab equivalent. Done when `invoke lint` passes and, in the lab, the key gets the forced command instead of a shell and `-L` forwarding is refused.

## 5. Role skeleton, release and secrets

- [ ] 5.1 Create `roles/agent_worker` (defaults, `meta/argument_specs.yml`, tasks, handlers) and `playbooks/agent_worker.yml`, and add it to the staged `site-*.yml` after `http` and `users`. Add its keys to `inventories/group_vars/{production,testlab}/agent_worker.yml` and `inventories/test/`:
  - `app.version`/`sha256`; subdomain, webhook path, trigger label, allowed senders
  - repositories with `egress` and `instructions`
  - guest size and `accel`; `idle_timeout`, `job_timeout`
  - pinned cloud image, Claude Code and `claude-agent-sdk`

  Done when `invoke lint` passes.
- [ ] 5.2 Install the host packages (`webhook`, `squid`, `qemu-system-x86`, `qemu-utils`, `cloud-image-utils`, `socat`, `gitleaks`, `python3-jwt`) without recommends, and stop and mask `squid.service`. Download and verify the release into `/opt/agent-worker/<version>` behind `current`, plus the pinned host Claude Code. Add the Renovate managers. Done when molecule asserts the mask and the symlink, and a wrong checksum fails the run before anything is installed.
- [ ] 5.3 Create `agent-hook` and `agent-worker`, the spool, `sessions/`, `runs/` and `token/` directories with the modes and default ACLs of the contract, and render `/etc/agent-worker/config.toml`. Done when molecule asserts the modes and ACLs and `invoke test-static` renders the config.
- [ ] 5.4 Vault-encrypt the webhook secret, the App key and the initial Claude token per environment. Deploy the first two `0600` with `no_log`, and the token with `force: false`. Allowlist any fake lab value in `.gitleaks.toml` with its reason. Done when `invoke lint` and the gitleaks job pass, and a second deploy after replacing `token/current` keeps the replacement.

## 6. Webhook trigger

- [ ] 6.1 Template the hook file (HMAC, event, action, label, repository and sender as one `and`, running `agent-worker enqueue`) and the `webhook` unit override on `127.0.0.1` as `agent-hook` with systemd sandboxing. Done when molecule posts signed and unsigned payloads with `curl` and only the valid labelled-by-owner one leaves a spool file, once even when posted twice.
- [ ] 6.2 Template the nginx vhost per served domain: one proxied path, 404 elsewhere, `client_max_body_size 1m`, `limit_req`, and `nginx -t` on every run. Done when `invoke test-static` renders it and molecule shows 404 on `/`.

## 7. Golden image, launcher and egress

- [ ] 7.1 Write the golden-image build as a oneshot unit the role starts and waits for:
  - pinned cloud image verified by sha256
  - cloud-init provisioning through the build squid config
  - packages, Claude Code, `claude-agent-sdk`, the application `.pyz`, the `agent` user and `/home/agent/work`
  - proxy settings and `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`
  - image named by the hash of its inputs; the old image removed after success

  Done when a second run with unchanged inputs builds nothing, and a search of the image finds none of the three secrets.
- [ ] 7.2 Render `/etc/agent-worker/egress/<key>.conf` per repository (loopback, `api.anthropic.com` plus `egress`, CONNECT 443, HTTP 80, deny all, log to the run directory) and the build config. Done when `invoke test-static` renders them and `squid -k parse` accepts each.
- [ ] 7.3 Write the `agent-guest` launcher (`shellcheck`-clean), with `start <job-id> <repo-key>`, `stop <job-id>` and `stop --all`:
  - `flock`
  - overlay and seed ISO
  - squid from the key's config
  - QEMU with `restrict=on`, `guestfwd ... -cmd:socat`, SSH `hostfwd` on `127.0.0.1` and caps from `agent_worker.guest`
  - `timeout` at `job_timeout`
  - cleanup on every exit

  Done when, in the lab:
  - a guest fetches an allowed host through the proxy
  - `CONNECT example.com:443` and a direct `nc` both fail
  - a second `start` is refused
  - a guest past `job_timeout` is stopped with its overlay removed
- [ ] 7.4 Write `agent-worker.path` and `agent-worker.service` (`agent-worker dispatch`, `SupplementaryGroups=kvm`, `CPUWeight=20`, `IOWeight=20`, sandboxing, `ExecStopPost=agent-guest stop --all`), plus a tmpfiles rule that ages out `runs/` and finished `sessions/` after 30 days. Done when killing the dispatcher mid-job leaves no QEMU, squid or overlay behind, and a guest that fails to boot leaves the unit `failed`.

## 8. Documentation

- [ ] 8.1 Write `doc/AGENT.adoc`, included from `README.adoc`. It covers:
  - the inventory keys and the contract version
  - adding a repository and its `egress`
  - connecting to the **tunnel address**, not the public one
  - what the guest can and cannot reach
  - rotating the webhook secret, the App key and the Claude token
  - a link to the application repository for usage and the event format

  Done when `invoke docs` builds.

## 9. Verify

- [ ] 9.1 Deploy to `yuggoth` with `accel: tcg` and the lab App on the scratch repository. Label an issue whose prompt forces a question, answer it from a phone SSH client through `agent-attach`, and let the agent finish. Done when:
  - a PR appears on a new `agent/` branch
  - the issue carries the application's comments
  - the guest's overlay is gone
  - the squid log shows only allowed hosts
- [ ] 9.2 Deploy to `carcosa` and point the production App's webhook at `https://agent.drehtuer.net/<path>`. Check that a ping is answered and an unsigned `curl` is rejected. Run one real issue end to end on a listed repository. Done when the PR exists, its secret-bearing CI jobs wait for approval, `SystemdUnitFailed` stays quiet, and no production load alert fired during the job.
- [ ] 9.3 Run `invoke lint`, `invoke test-static` and `invoke test` on the final state.

## Workflow follow-up

- Archive with `openspec archive add-agent-worker` once 9.2 is verified on `carcosa`; that creates `openspec/specs/agent-worker/spec.md` and folds the `users` delta in.
- Follow-up changes, here or in `drehtuer/agent-worker`:
  - parking waiting sessions
  - push notifications for the app
  - a local-model backend
  - image generation
  - the split-tunnel WireGuard peers and home power-on path the last two need
