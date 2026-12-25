# Tasks

## 1. Application repository (outside this repo; blocks group 4 onwards)

- [ ] 1.1 Create the `agent-worker` repository and carry over the design from `design.md` ("The contract between role and application" and "What the application provides") as its own specs. Done when the repository holds the contract, version 1, as a document this role can point to.
- [ ] 1.2 Publish a first release there with `agent-worker-<version>.pyz` and its sha256, implementing `enqueue`, `dispatch`, `attach` and `session-server` against contract 1. Done when the release exists and its checksum matches the asset.

## 2. Forgejo side

- [ ] 2.1 Add `forgejo.webhook.allowed_hosts` to `roles/forgejo` (`meta/argument_specs.yml`, `[webhook] ALLOWED_HOST_LIST` only when set) and set it to `127.0.0.9/32`. Extend `tests/static.yml` for both cases. Done when, on the lab, a webhook to a listener on `127.0.0.9` is delivered and one to `127.0.0.1` is refused in the delivery log.
- [ ] 2.2 In ansible-forgejo, create the account `agent` with read access to each listed repository, its forks, and its token (`write:repository`, `write:issue`, limited to the listed repositories and the forks). Done when, with that token, a push to a listed repository is refused, a push to the fork works, and another private repository answers 404.
- [ ] 2.3 In ansible-forgejo, create the signed webhook (issue assignment events only) in each listed repository. Done when Forgejo's delivery log shows an `assigned` delivery for a test issue.
- [ ] 2.4 Bring `move-ci-to-forgejo` in line: agent tasks on `carcosa` are this worker, not workflows, and `agent` works from a fork instead of `agent/*` branches. Keep the catch-all branch rule, which the job token and `renovate` still need. Check on the lab whether "Approve once" covers later pushes to the same pull request, and what the job token of an approved fork run may write. Record both in `design.md`. Done when `openspec validate --all --strict` passes and the two changes no longer contradict each other.

## 3. Restricted keys in `users`

- [ ] 3.1 Add optional `key_options` to `users.authorized_keys` (`meta/argument_specs.yml`, passed to `authorized_key`) and extend the role's molecule scenario. Done when an entry with options is written with them, a second run is idempotent, and entries without options are unchanged.
- [ ] 3.2 Add the `agent-attach` account (no password, `/bin/sh`) and its phone key with `restrict,pty,from="<WireGuard ranges>",command="/opt/agent-worker/current/agent-worker attach"` to the production users inventory, and a lab equivalent. Done when `invoke lint` passes and, in the lab, the key gets the forced command instead of a shell and `-L` forwarding is refused.

## 4. Role skeleton, release and secrets

- [ ] 4.1 Create `roles/agent_worker` (defaults, `meta/argument_specs.yml`, tasks, handlers) and `playbooks/agent_worker.yml`, and add it to the staged `site-*.yml` after `forgejo` and `users`. Add its keys to `inventories/group_vars/{production,testlab}/agent_worker.yml` and `inventories/test/`:
  - `app.version`/`sha256`; webhook address and port, Forgejo user, allowed senders
  - repositories with `egress` and `instructions`
  - guest size and `accel`; `idle_timeout`, `job_timeout`
  - pinned cloud image, Claude Code and `claude-agent-sdk`

  Done when `invoke lint` passes.
- [ ] 4.2 Install the host packages (`webhook`, `squid`, `qemu-system-x86`, `qemu-utils`, `cloud-image-utils`, `socat`, `gitleaks`) without recommends, and stop and mask `squid.service`. Download and verify the release into `/opt/agent-worker/<version>` behind `current`, plus the pinned host Claude Code. Add the Renovate managers. Done when molecule asserts the mask and the symlink, and a wrong checksum fails the run before anything is installed.
- [ ] 4.3 Create `agent-hook` and `agent-worker`, the spool, `sessions/`, `runs/` and `token/` directories with the modes and default ACLs of the contract, and render `/etc/agent-worker/config.toml`. Done when molecule asserts the modes and ACLs and `invoke test-static` renders the config.
- [ ] 4.4 Vault-encrypt the webhook secret, the Forgejo token and the initial Claude token per environment. Deploy the first two `0600` with `no_log`, and the token with `force: false`. Allowlist any fake lab value in `.gitleaks.toml` with its reason. Done when `invoke lint` and the gitleaks job pass, and a second deploy after replacing `token/current` keeps the replacement.

## 5. Webhook trigger

- [ ] 5.1 Template the hook file (HMAC, event, action, assignee, repository and sender as one `and`, running `agent-worker enqueue`) and the `webhook` unit override on `127.0.0.9` as `agent-hook` with systemd sandboxing. Done when molecule posts recorded Forgejo payloads with `curl` and only the signed assignment to `agent` by an allowed sender leaves a spool file, once even when posted twice.

## 6. Golden image, launcher and egress

- [ ] 6.1 Write the golden-image build as a oneshot unit the role starts and waits for:
  - pinned cloud image verified by sha256
  - cloud-init provisioning through the build squid config
  - packages, Claude Code, `claude-agent-sdk`, the application `.pyz`, the `agent` user and `/home/agent/work`
  - proxy settings and `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`
  - image named by the hash of its inputs; the old image removed after success

  Done when a second run with unchanged inputs builds nothing, and a search of the image finds none of the three secrets.
- [ ] 6.2 Render `/etc/agent-worker/egress/<key>.conf` per repository (loopback, `api.anthropic.com` plus `egress`, CONNECT 443, HTTP 80, deny all, log to the run directory) and the build config. Done when `invoke test-static` renders them and `squid -k parse` accepts each.
- [ ] 6.3 Write the `agent-guest` launcher (`shellcheck`-clean), with `start <job-id> <repo-key>`, `stop <job-id>` and `stop --all`:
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
- [ ] 6.4 Write `agent-worker.path` and `agent-worker.service` (`agent-worker dispatch`, `SupplementaryGroups=kvm`, `CPUWeight=20`, `IOWeight=20`, sandboxing, `ExecStopPost=agent-guest stop --all`), plus a tmpfiles rule that ages out `runs/` and finished `sessions/` after 30 days. Done when killing the dispatcher mid-job leaves no QEMU, squid or overlay behind, and a guest that fails to boot leaves the unit `failed`.

## 7. Documentation

- [ ] 7.1 Write `doc/AGENT.adoc`, included from `README.adoc`. It covers:
  - the inventory keys and the contract version
  - adding a repository and its `egress`
  - connecting to the **tunnel address**, not the public one
  - what the guest can and cannot reach
  - starting a job, running one again, and approving its CI (look at `.forgejo/` first, "Approve once")
  - rotating the webhook secret, the Forgejo token and the Claude token
  - a link to the application repository for usage and the event format

  Done when `invoke docs` builds.

## 8. Verify

- [ ] 8.1 Deploy to the lab with `accel: tcg` and a scratch repository on the lab Forgejo. Assign an issue whose prompt forces a question to `agent`, answer it from a phone SSH client through `agent-attach`, and let the agent finish. Done when:
  - a pull request from the fork appears, and its workflow run waits for approval
  - the issue carries the application's comments
  - labelling and renaming the issue started no second job, and neither did adding a second assignee after the job ended
  - removing `agent` and assigning it again did start one
  - the guest's overlay is gone
  - the squid log shows only allowed hosts
- [ ] 8.2 Deploy to `carcosa`. Check that an unsigned `curl` to the daemon is rejected, that only the daemon is bound to `127.0.0.9` in `ss -ltn`, and that the only services listening on every address are nginx, Postfix, Dovecot, sshd and the runner's job cache. Run one real issue end to end on a listed repository. Done when the pull request exists, its CI waits for approval, `SystemdUnitFailed` stays quiet, and no production load alert fired during the job.
- [ ] 8.3 Run `invoke lint`, `invoke test-static` and `invoke test` on the final state.

## Workflow follow-up

- Archive with `openspec archive add-agent-worker` once 8.2 is verified on `carcosa`; that creates `openspec/specs/agent-worker/spec.md` and folds the `forgejo` and `users` deltas in.
- Follow-up changes, here or in `agent-worker`:
  - parking waiting sessions
  - push notifications for the app
  - a local-model backend
  - image generation
  - the split-tunnel WireGuard peers and home power-on path the last two need
