---
name: run-ansible
description: Build, lint, and test this Ansible role/playbook repo. Use when asked to run its tests, run molecule, lint it, render templates, check for drift, or verify a role/playbook change actually works. Not a web/desktop app — driven via the `invoke` task runner and the `.claude/skills/run-ansible/smoke.sh` driver.
---

This repo is Ansible automation (roles + playbooks), not a running app — there's nothing to launch or screenshot. It's driven through `invoke` tasks (`tasks.py`), and the primary agent path is `.claude/skills/run-ansible/smoke.sh`, which runs the static tests and then molecule if Docker is reachable. All paths below are relative to the repo root.

## Where to run it

Everything runs **inside the Dev Container** — the shared `ansible` build container plus `.devcontainer/Dockerfile`, the same image CI runs in. Claude Code runs on the host, so wrap every command in `devcontainer exec`:

```bash
devcontainer up   --workspace-folder .     # once; reuses a running container
devcontainer exec --workspace-folder . invoke lint
```

Below, commands are written as they run *inside*; prefix them with `devcontainer exec --workspace-folder .` from the host.

## Prerequisites

Nothing to install by hand. The container's `postCreateCommand` installs the locked toolchain — `uv sync --frozen --no-build` (ansible-core, ansible-lint, yamllint, ruff, shellcheck, actionlint, zizmor, prek, molecule, invoke, badkeys from `uv.lock`), the collections from `requirements.yml`, and Antora via `npm ci` — and `.venv/bin` and `node_modules/.bin` are on `PATH`. Verify:

```bash
which invoke ansible-playbook ansible-lint molecule docker
docker info --format '{{.ServerVersion}}'   # the host's daemon, via the bind-mounted socket
```

After a change to `uv.lock`, `requirements.yml` or `package-lock.json` (a Renovate PR, say), rerun the installs:

```bash
uv sync --frozen --no-build
ansible-galaxy collection install --requirements-file requirements.yml
npm ci --ignore-scripts --no-fund --no-audit
```

## Run (agent path)

```bash
devcontainer exec --workspace-folder . .claude/skills/run-ansible/smoke.sh
```

This always runs `invoke test-static` (renders every `*.j2` template and validates every `meta/argument_specs.yml` against the fake `inventories/test/` inventory — no host or container needed, takes a few seconds). It then checks `docker info`; if that succeeds it runs `invoke test-molecule` (extra args are passed through, e.g. `--role=users` to test one role), otherwise it prints why it skipped rather than hanging. A scenario ends with:

```
SCENARIO RECAP
default : actions=12  successful=7  disabled=0  skipped=0  missing=6  failed=0
```

(`missing=6` is expected — these scenarios don't define `side_effect`/`verify`/a second `cleanup`, which molecule reports as "missing playbook" rather than a failure.)

Test one role directly, bypassing the driver:

```bash
invoke test-molecule --role=users
# or: cd roles/users && molecule test
```

`invoke test-molecule` without `--role` discovers every role under `roles/*/molecule/*/molecule.yml` and runs each in turn.

## Test

```bash
invoke test-static      # no container, no docker needed
invoke test-alerts      # promtool over the alert rules; first run downloads it
invoke test-molecule    # needs the docker socket
invoke lint             # yamllint --strict, ansible-lint (production profile), ruff, shellcheck, actionlint, zizmor, prek, asciidoctor
invoke lint --fix       # same, applying what the tools can fix automatically
```

## Run (human path)

Applying a playbook against real machines or checking drift needs the vault password and SSH access to real hosts, neither of which exist in a sandbox — don't attempt these here:

```bash
invoke run-playbook --playbook=playbooks/users.yml --ask-become-pass
invoke check-drift   # --check --diff against inventories/machines.yml, local only
```

## Gotchas

- **Docker comes from the host.** `devcontainer.json` bind-mounts the host's `/var/run/docker.sock` rather than running a nested `dockerd`. Its `postStartCommand` runs `sudo host-access`, which adds `builder` to a group with the socket's GID — the only thing `builder` may do with `sudo`. Every `devcontainer exec` is a new process and has the group; a shell that was started before `host-access` ran does not (`id` lacks `docker-host`) and gets `permission denied while trying to connect to the docker API`. Use a new `devcontainer exec`, don't try `sudo docker` — there is no such rule.
- **One environment for everything.** ansible-core, molecule, its docker driver (with `docker`/`requests`) and ansible-lint are all in `.venv`, and the collections in `~/.ansible/collections`, which both the repo's `ansible.cfg` and molecule search. There is no second ansible or second set of collections to fall out of step — if a module or collection is missing, it is missing from `uv.lock` or `requirements.yml`, and the fix goes there.
- **Molecule needs an init-enabled image**, not a plain `ubuntu:26.04` — most roles use `systemd_service`, which needs PID 1 to be systemd. Scenarios already pull `geerlingguy/docker-ubuntu2604-ansible` (pinned by digest) with `privileged: true` and `/lib/systemd/systemd` as the command; don't change that.
- **The workspace is at the host's path inside the container**, not under `/workspaces`, so paths molecule hands the host's daemon mean the same on both sides. Don't change `workspaceMount`.
- **`invoke test-molecule --role=<name>` only accepts roles that actually have a scenario** (`roles/<name>/molecule/*/molecule.yml`). Passing an unknown name fails fast with the list of available roles rather than doing anything.

## Troubleshooting

- **`permission denied while trying to connect to the docker API at unix:///var/run/docker.sock`**: this process predates `sudo host-access` — run the command through a new `devcontainer exec`, or reload the VS Code window.
- **`<tool>: not found, run ...`** from `invoke` or the pre-commit hook: the toolchain is not installed (a fresh clone, or a new lock) — run the three install commands under *Prerequisites*.
- **`Collection '...' not found`**: the collections were not installed into `~/.ansible/collections` — `ansible-galaxy collection install --requirements-file requirements.yml`. A collection a new role needs belongs in `requirements.yml`.
- **`ERROR Unable to contact the Docker daemon`**: the socket genuinely isn't mounted or the host daemon is down — a container-configuration problem (check `devcontainer.json`'s docker.sock mount), not something a workaround in this repo fixes.
