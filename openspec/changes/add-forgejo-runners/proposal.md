# Add Forgejo runners on carcosa and Cthugha

## Why

Forgejo runs no jobs by itself. Jobs go to runners, routed by label:
- `carcosa` compiles and runs the Claude jobs. Claude is a hosted model, so those jobs are light on CPU.
- `Cthugha` (the workstation: RTX 4070 SUPER with 12 GB, 64 GB RAM) runs a local model of about 35B parameters, one task at a time.
- `Azathoth` renders images. The model on `Cthugha` calls it as a tool, so it needs no runner.

Runners poll Forgejo outbound, so `Cthugha` needs nothing reachable from outside. While it is off, its jobs wait in Forgejo's queue.

## What Changes

- **A new role `forgejo_runner` for `carcosa`.**
  - It installs forgejo-runner from a pinned release with a checksum, kept current by Renovate.
  - The runner runs as a dedicated unprivileged user `runner` with lingering enabled and its own rootless Podman (Ubuntu archive), through the user's Podman socket.
  - It never uses the system Docker socket. That daemon runs the Valheim, fail2ban-ui and Grafana containers, and access to it amounts to root on the host.
- **carcosa's labels are `build` and `claude`.** The job image is the shared `ansible` image pinned by digest, plus the images each project names. Capacity is above 1, so a job waiting on something slow does not hold up builds.
- **Resource caps.** The runner and its containers run in their own systemd slice with `MemoryMax` and `CPUQuota`, so compiling cannot starve mail, Nextcloud or DNS. The values are decided in `design.md`.
- **Jobs reach Forgejo and Artifact Keeper through the tunnel address, never through loopback.**
  - Rootless networking does not reach the host's loopback by default, so jobs cannot connect to MariaDB, PostgreSQL, Redis, Dovecot or the exporters on `127.0.0.1`.
  - Jobs resolve `git.<domain>` and `artifacts.<domain>` to `10.7.0.1` (unbound gives the host the tunnel answer, `add-forgejo`) and connect there. On `carcosa` that address is local, so the traffic never actually passes through WireGuard. Jobs on `Cthugha` take the same names through the real tunnel.
  - **Consequence:** a job can reach whatever listens on the tunnel address or on all addresses, exactly like a WireGuard peer can. Services bound to loopback stay out of reach. If that turns out too wide, an owner match on the `runner` user in the firewall narrows it. Decide in `design.md` after listing what listens on `10.7.0.1` and on all addresses.
  - Test this on the lab: a job reaches Forgejo by name and is refused on `127.0.0.1`.
- **Registration.** The runner is registered offline with a vaulted pre-shared secret (`forgejo forgejo-cli actions register --secret` on the server, `forgejo-runner create-runner-file --secret` on the runner). Its state file is owned by `runner`, mode `0600`. A registration token from ansible-forgejo is the fallback if the pinned releases lack that path.
- **The `Cthugha` runner:**
  - label `llm-local`, capacity 1;
  - runs inside WSL2 with rootless containers, never in host mode. Agents push branches in the same repository, so any workflow there can name any label and would otherwise run directly on the workstation;
  - the model server (for example Ollama) runs natively on Windows. That gives it all 64 GB, whereas WSL2 sees about half by default, and direct GPU access without CUDA inside WSL. Jobs call it over HTTP;
  - the model server takes one request at a time (`OLLAMA_NUM_PARALLEL=1` or the equivalent), so interactive use and a job do not compete;
  - it reaches Forgejo as a WireGuard peer;
  - jobs there need no model token, only the job's own Forgejo token.
- **`Azathoth`** is reached from `Cthugha` over the LAN. It has no runner, no Forgejo account and no secrets.
- **The `Cthugha` and `Azathoth` setup lives in an Ansible repository on Forgejo, not here.** This repository builds the drehtuer.net server. Two options, still to choose:
  - roles added to ansible-workstation, which already configures workstations;
  - a new repository, if the runner, model server and rendering roles turn out large enough to stand on their own.

  Here, this change defines only the rules every runner must meet: rootless containers, no host mode, and its labels.

## Capabilities

### New Capabilities

- `forgejo-runner`: the runner on `carcosa` (user, rootless Podman, labels, capacity, resource caps, jobs reaching services through the tunnel address and never through loopback, registration) and the rules any other runner must meet: rootless containers only, never host mode.

### Modified Capabilities

None.

## Impact

- New `roles/forgejo_runner` and `playbooks/forgejo_runner.yml`. Inventory keys go in `group_vars/{production,testlab}` and `inventories/test` (the vaulted registration secret).
- `.github/renovate.json5` and `tests/check_pins.py` get the runner pin.
- `wireguard.peers` gains `Cthugha` if it is not a peer already. That is inventory data, not a requirement change.
- Later, `add-artifact-keeper` adds the cache mirror settings (Gradle, Maven, uv/pip, npm, Cargo, registry mirrors) to the runner job images, so projects build through the cache without changes of their own.
- **Verified** by registering a runner on `yuggoth` against the lab Forgejo, then on `carcosa`, and running one test workflow per label:
  - a `build` job;
  - a job that tries to reach `127.0.0.1:5432` and is refused;
  - an `llm-local` job that waits while `Cthugha` is off and runs once it is back.
- No maintenance window. Depends on `add-forgejo`.
