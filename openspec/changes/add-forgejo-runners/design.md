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
- The cache mirror settings in job images (`add-artifact-keeper`).
- Porting workflows.

## Decisions

### Rootless Podman under the `runner` user, not rootless Docker or the system daemon
- Podman is in Ubuntu's main archive and rootless by design. Its user socket speaks the Docker API, which forgejo-runner uses.
- Rootless Docker would need Docker's upstream packaging (`dockerd-rootless-setuptool.sh` is not part of `docker.io`).
- The system daemon is out entirely: one job mounting `/` would own the host.
- Prerequisites:
  - the `uidmap` package and `/etc/subuid` and `/etc/subgid` ranges for `runner`;
  - lingering, so `podman.socket` runs as a user service without a login.
- Ubuntu ships an AppArmor profile that lets Podman create user namespaces under the restriction. Task 2.3 checks that on the lab before anything relies on it.

### The runner is itself a user service of `runner`
- Running forgejo-runner as `systemctl --user` under `runner` puts it and every container it starts in the same `user-<uid>.slice`.
- One drop-in on that slice (`MemoryMax`, `CPUQuota` from `forgejo_runner.limits`) caps the whole tree.
- A system unit with its own `Slice=` would cap the runner process but not the containers, which Podman's user service starts.
- Starting values for `carcosa`: `MemoryMax` at about half of RAM, `CPUQuota` at the core count minus one, times 100 %. Adjust after watching a few builds in Grafana.

### Reaching Forgejo and Artifact Keeper through the tunnel address
- Rootless networking (pasta) does not map the host's loopback into the container, so `127.0.0.1` inside a job is the container's own.
- Jobs resolve the service names to `10.7.0.1` (unbound's override) and connect there. On `carcosa` that connection never actually passes through WireGuard: the kernel delivers it over loopback, which the firewall accepts. Jobs on `Cthugha` take the same names through the real tunnel.
- **Consequence:** a job can reach anything listening on `10.7.0.1` or on all addresses: nginx (all its tunnel and public vhosts), unbound, sshd, Postfix, Dovecot, NSD. That is the same reach a WireGuard peer has, and every one of those services authenticates.
- **Option kept in reserve:** an `OUTPUT` rule with `-m owner --uid-owner runner` that allows the runner user only `10.7.0.1:443`, DNS, the cache port and outbound internet. It is not added now: it makes the firewall role aware of a second role's user, and nothing on the list above is open without credentials.

### Job cache on the tunnel address
- forgejo-runner's built-in cache server (`actions/cache`) must be reachable from job containers, which cannot reach the host's loopback.
- It binds `10.7.0.1` on a fixed port that is not in the firewall allow-list: local jobs reach it over loopback delivery, and peers are refused by the default-deny INPUT policy.
- Fixing the port also keeps it stable for that reasoning, rather than a random high port.
- A socket bound to `10.7.0.1` fails while `wg0` is down, for example when the runner starts before the tunnel at boot. The runner is a user service of `runner`, which cannot order itself after the system unit `wg-quick@wg0`, so it gets `Restart=always` with `RestartSec=10s` and retries until the address exists. Only the runner is affected while it waits, and jobs simply stay queued. *Alternative:* `ip_nonlocal_bind`, a host-wide sysctl that `add-forgejo` keeps as a fallback only.

### Registration with a pre-shared secret
- Forgejo can register a runner offline from a shared secret: `forgejo forgejo-cli actions register --secret` on the server, and `forgejo-runner create-runner-file --secret` on the runner. That fits Ansible better than a one-time token pasted from the web interface.
- The secret is vaulted per runner, so re-running is idempotent and no interactive step exists.
- If the pinned releases lack that path, fall back to a registration token generated by ansible-forgejo and handed over through the vault.

### Labels and capacity
- On `carcosa`: `build` and `claude`, both mapped to `docker://<ansible image>@sha256:<digest>`, capacity 2.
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

- **pasta's handling of a connection to the host's own tunnel address is assumed, not yet observed.** → Task 4.2 proves it on the lab before production. If it fails, the network mode is changed (pasta options or a bridged Podman network) on the lab and recorded here before production. Loopback must stay unreachable in any replacement.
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
