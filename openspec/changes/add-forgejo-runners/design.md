# Design

## Context

See `proposal.md` for why. Constraints on `carcosa`:

- **The system Docker daemon** (`roles/docker`) runs the Valheim, fail2ban-ui and Grafana containers. Anyone who can reach its socket is effectively root.
- **The firewall** (`roles/firewall`) is default-deny on INPUT with a per-port allow-list that applies on every interface. Outgoing traffic is unrestricted, and loopback is accepted.
- **Forgejo** (`add-forgejo`) listens on the tunnel addresses only. unbound gives the host itself the tunnel answer for `git.<domain>`, and later `artifacts.<domain>`.
- **User namespaces:** Ubuntu restricts unprivileged user namespaces through AppArmor. The current GitHub review workflow has to switch that off with `sysctl` on a throwaway runner, and that is not acceptable on `carcosa`.
- **Other services** on the host bind loopback (PostgreSQL, MariaDB, Redis, exporters, Forgejo itself), the tunnel address (unbound, nginx for tunnel-only names) or all addresses (sshd, Postfix, Dovecot, NSD, nginx for public sites).

## Goals / Non-Goals

**Goals:**
- Jobs on `carcosa` cannot gain root, cannot reach loopback services, and cannot starve the host.
- One labelling scheme across hosts, so a workflow names what it needs (`build`, `claude`, `llm-local`), not a machine.
- A written contract for runners on other hosts.

**Non-Goals:**
- Managing `Cthugha` or `Azathoth` from this repository.
- The container engine inside jobs that molecule needs (`move-ci-to-forgejo`).
- Sending the jobs' downloads through the cache (`add-artifact-keeper`).
- Porting workflows.

## Decisions

### Rootless Podman under the `runner` user, not rootless Docker or the system daemon
- Podman is in Ubuntu's main archive and rootless by design. Its user socket speaks the Docker API, which forgejo-runner uses.
- Rootless Docker would need Docker's upstream packaging (`dockerd-rootless-setuptool.sh` is not part of `docker.io`).
- The system daemon is out entirely: one job mounting `/` would own the host.
- Prerequisites:
  - the `uidmap` package and `/etc/subuid` and `/etc/subgid` ranges for `runner`;
  - lingering, so `podman.socket` runs as a user service without a login.
- Ubuntu ships an AppArmor profile that lets Podman create user namespaces under the restriction. Confirmed on the lab (task 2.3): `kernel.apparmor_restrict_unprivileged_userns` stays `1` and job containers start.
- The packages Podman only recommends have to be named, since the role installs without recommends: `uidmap`, `passt`, `aardvark-dns` and `dbus-user-session`.
- **The socket goes into the unit's `DOCKER_HOST`, never into `container.docker_host`.** The runner mounts whatever socket `docker_host` names into every job. `-` keeps it out.
- **`container.options: --pids-limit=2048` is set in the runner's configuration.** As soon as a job sets any `container.options`, the runner sends a process limit of 0. Docker takes that as unlimited, Podman as no processes at all, and every command in the job fails with "can't fork". 2048 is Podman's own default.

### The runner is itself a user service of `runner`
- Running forgejo-runner as `systemctl --user` under `runner` puts it and every container it starts in the same `user-<uid>.slice`.
- One drop-in on that slice (`MemoryMax`, `CPUQuota` from `forgejo_runner.limits`) caps the whole tree.
- A system unit with its own `Slice=` would cap the runner process but not the containers, which Podman's user service starts.
- Starting values for `carcosa`: `MemoryMax=32G` (half of RAM), `CPUQuota=700%` (the thread count minus one), and `MemorySwapMax=0`, so a job at its limit is killed instead of pushing the host into swap. Adjusted to 24G after watching builds: see `move-ci-to-forgejo`, design, the molecule runner.

### Reaching Forgejo and Artifact Keeper through the tunnel address
- Rootless networking (pasta) does not map the host's loopback into the container, so `127.0.0.1` inside a job is the container's own.
- Jobs resolve the service names to `10.7.0.1` (unbound's override) and connect there. On `carcosa` that connection never actually passes through WireGuard: the kernel delivers it over loopback, which the firewall accepts. Jobs on `Cthugha` take the same names through the real tunnel.
- **Consequence:** a job can reach anything listening on `10.7.0.1` or on all addresses: nginx (all its tunnel and public vhosts), unbound, sshd, Postfix, Dovecot, NSD. That is the same reach a WireGuard peer has, and every one of those services authenticates.
- **Option kept in reserve:** an `OUTPUT` rule with `-m owner --uid-owner runner` that allows the runner user only `10.7.0.1:443`, DNS, the cache port and outbound internet. It is not added now: it makes the firewall role aware of a second role's user, and nothing on the list above is open without credentials.

### Job cache kept in by the firewall
- forgejo-runner's built-in cache (`actions/cache`) is a server and a proxy in front of it. Both listen on every address, and v13 has no setting for the bind address: `cache.host` is only what jobs are told.
- So the ports are fixed (8098 and 8099), `cache.host` is `10.7.0.1`, and the default-deny INPUT policy does the rest: local jobs reach the proxy over loopback delivery, peers and the internet are refused. The role refuses to run while either port is in `firewall.rules.tcp`, and the static test checks the same.
- *Measured on the lab:* a WireGuard peer reaches `10.7.0.1:443` and is refused on 8098 and 8099, as is a host outside the tunnel; the second job of a workflow hits the cache.
- The runner cannot reach Forgejo while `wg0` is down, for example at boot, and exits. It is a user service of `runner`, which cannot order itself after the system unit `wg-quick@wg0`, so it has `Restart=always` with `RestartSec=10s` and no start limit. On the lab it was back within seconds of the tunnel and ran the jobs queued meanwhile.

### Registration with a pre-shared secret
- `forgejo forgejo-cli actions register --secret-stdin` writes the runner's record on the Forgejo host from a shared secret, offline. That fits Ansible better than a one-time token pasted from the web interface.
- `forgejo-runner create-runner-file` and the `.runner` state file are deprecated in v13. The configuration names the connection instead (`server.connections`: URL, UUID, and `token_url` pointing at a file with the secret), so there is no state file at all.
- The UUID is derived from the secret: the ASCII codes of its first 16 characters. The role computes it, so the configuration can be compared in check mode, and fails if Forgejo's answer differs.
- The secret is vaulted per environment. Registering again updates the record with the same first 16 digits, so it runs on every deploy, needs no interactive step, and brings back a runner deleted in the web interface.

### Labels and capacity
- On `carcosa`: `build` and `claude`, both mapped to `docker://<ansible image>@sha256:<digest>`, capacity 3 (2 at first).
- No label anywhere maps to `host`.
- `llm-local` is reserved for runners next to a GPU, capacity 1.

### Runners on other hosts: the contract
`Cthugha`'s runner:
- runs inside WSL2 with rootless containers;
- has label `llm-local` and capacity 1;
- reaches Forgejo as a WireGuard peer.

The model server runs natively on Windows, which gives it all 64 GB of RAM and direct access to the RTX 4070 SUPER; WSL2 sees about half the RAM by default. It takes one request at a time (`OLLAMA_NUM_PARALLEL=1` or the equivalent), so a job and interactive use do not compete. Jobs reach it over HTTP from inside WSL; WSL's mirrored networking mode makes the Windows host reachable at `localhost`.

`Azathoth` is called by the model on `Cthugha` as a rendering tool over the LAN. It has no runner and no Forgejo account.

All of this is configured from an Ansible repository on Forgejo, either ansible-workstation or a new one. This repository holds only the contract (spec requirement "Rules for runners on other hosts").

## Risks / Trade-offs

- **pasta's handling of a connection to the host's own tunnel address** was assumed and is now observed: a job clones from `https://git.<domain>/` over IPv4 and IPv6 names, and `127.0.0.1`, `::1`, `host.containers.internal` (169.254.1.2) and the host's own address all refuse the PostgreSQL, Redis and Forgejo ports.
- **AppArmor denies Podman's signal to `pasta`.** Ubuntu's `pasta` profile does not accept it, so the kernel log shows one `DENIED ... signal ... peer="podman"` when the last job's network is torn down. → Harmless: `pasta` exits by itself, and no process, network or container was left on the lab.
- **Old job images pile up** in `/var/lib/forgejo-runner`, one per digest bump. → Not cleaned up by the role yet. `podman image prune` as `runner` frees them; see `doc/FORGEJO.adoc`.
- **A kernel exploit from a rootless container still reaches the host.** → Accepted: the host keeps unattended kernel updates and reboots (`apt` role), and the runner holds no secrets of its own beyond its registration.
- **The slice caps are guesses at first.** → Watched in Grafana. The values are inventory data, so tuning them is not a code change.
- **A long `llm-local` queue while `Cthugha` is off.** → Bounded by Forgejo's abandoned-job timeout (96 h, `add-forgejo`). Workflows that must finish should not depend on `llm-local`.

## Migration Plan

New service, nothing switches over:
1. Lab runner registered against the lab Forgejo.
2. Production runner.
3. `Cthugha`'s runner, from its own repository.

Rollback: stop and disable the user service and delete the runner in Forgejo.

## Open Questions

- Whether Cthugha's and Azathoth's roles go into ansible-workstation or a new repository. That affects only the other repository.
