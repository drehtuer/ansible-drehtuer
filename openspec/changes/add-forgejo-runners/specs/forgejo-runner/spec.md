# Spec Delta

## Purpose

Run Forgejo Actions jobs on hardware of our own: a runner on the host for builds and hosted-model agent jobs, isolated from the host's services, and the rules every other runner registered to the same Forgejo must meet.

## ADDED Requirements

### Requirement: Pinned, checksum-verified runner release
The role SHALL install forgejo-runner from the release named by `forgejo_runner.version`, verified against the sha256 pinned next to it, and SHALL fail on a mismatch before replacing the installed binary. The pin carries a `# renovate:` comment and `invoke check-pins` checks it against upstream.

#### Scenario: Checksum mismatch
- **WHEN** the downloaded binary's sha256 differs from the pinned value
- **THEN** the run fails and the installed runner keeps running

### Requirement: Dedicated unprivileged user
The runner SHALL run as the system user `runner`, which SHALL NOT be in the `docker` or `sudo` group, SHALL have its own `/etc/subuid` and `/etc/subgid` ranges, and SHALL have lingering enabled so its user services run without a login.

#### Scenario: Group membership
- **WHEN** the role has converged
- **THEN** `id runner` lists neither `docker` nor `sudo`, and `loginctl show-user runner -p Linger` reports `yes`

### Requirement: Jobs run in rootless Podman, never on the system Docker
The runner SHALL start job containers through the `runner` user's own Podman socket (`/run/user/<uid>/podman/podman.sock`) and SHALL NOT be given the system Docker socket, which runs the host's other containers and amounts to root on the host. Rootless Podman SHALL work under Ubuntu's unprivileged user-namespace restriction without that restriction being switched off host-wide.

#### Scenario: Runner configuration
- **WHEN** the runner's configuration is read
- **THEN** the service's `DOCKER_HOST` is the `runner` user's Podman socket, the configuration's `container.docker_host` is `-` (a socket named there would be mounted into every job), and `/var/run/docker.sock` appears nowhere

#### Scenario: Userns restriction stays on
- **WHEN** the role has converged
- **THEN** `kernel.apparmor_restrict_unprivileged_userns` keeps its distribution value and a test job still starts its container

### Requirement: Job containers are not privileged
Job containers SHALL run unprivileged, SHALL NOT have a container-engine socket mounted, and SHALL NOT be allowed to mount host paths beyond what the runner itself provides for the job workspace.

#### Scenario: Job inspects its environment
- **WHEN** a job lists `/var/run` and its capabilities
- **THEN** no `docker.sock` or `podman.sock` is present and the container is not privileged

#### Scenario: Workflow asks for more
- **WHEN** a workflow sets `container.volumes` to a host path or `container.options` to `--privileged`
- **THEN** the runner ignores both, and the job runs unprivileged and without the path

### Requirement: Labels and images
The runner on the host SHALL register the labels `build` and `claude`, each mapped to a container image pinned by digest (the shared `ansible` image by default), and SHALL NOT register any label that executes jobs directly on the host.

#### Scenario: Registered labels
- **WHEN** the runner is listed in Forgejo
- **THEN** its labels are `build` and `claude` and none of them maps to host execution

### Requirement: Capacity
The runner SHALL run at most `forgejo_runner.capacity` jobs at once (3 on production), so one job waiting on a slow remote service does not block every build.

#### Scenario: Three jobs queued
- **WHEN** three `build` jobs are queued
- **THEN** all run at the same time and a fourth waits

### Requirement: Resource caps
The `runner` user's slice (`user-<uid>.slice`), which holds the runner and every job container it starts, SHALL be capped with `MemoryMax`, `MemorySwapMax` and `CPUQuota` from `forgejo_runner.limits`, so compiling cannot starve mail, Nextcloud or DNS.

#### Scenario: A job exhausts memory
- **WHEN** a job allocates beyond the slice's `MemoryMax`
- **THEN** the kernel kills processes inside the slice and no service outside it is affected

### Requirement: Jobs reach services through the tunnel address, not loopback
Jobs SHALL reach Forgejo and Artifact Keeper by name, resolved to the tunnel address (`10.7.0.1`), and SHALL NOT be able to connect to services bound to the host's loopback (`127.0.0.1`, `::1`).

#### Scenario: Forge reachable
- **WHEN** a job clones from `https://git.<domain>/`
- **THEN** the name resolves to `10.7.0.1` and the clone succeeds

#### Scenario: Loopback services refused
- **WHEN** a job connects to `127.0.0.1:5432` or `127.0.0.1:6379`
- **THEN** the connection fails

### Requirement: Job cache reachable from jobs only
The runner's built-in cache for `actions/cache` listens on every address and offers no setting for it, so its two ports (cache server and proxy) SHALL be fixed, jobs SHALL be given the tunnel address to reach it at, and the role SHALL refuse to run while the firewall's allow-list holds either port. Local jobs then reach it, and WireGuard peers and the internet do not.

#### Scenario: Peer probes the cache port
- **WHEN** a WireGuard peer connects to the cache port on `10.7.0.1`
- **THEN** the firewall refuses the connection while local jobs keep using the cache

#### Scenario: Cache port opened by mistake
- **WHEN** `firewall.rules.tcp` holds one of the cache ports
- **THEN** the role fails before it changes anything

### Requirement: Registration secret is vaulted and stable
The runner SHALL be registered with Forgejo offline, using a vaulted secret of 40 hex digits whose first 16 identify the runner. The secret SHALL reach the runner as a file readable by root and the `runner` group only, SHALL NOT appear in the runner's configuration, on a command line or in a log, and re-running the role SHALL NOT register a second runner.

#### Scenario: Re-run
- **WHEN** the role runs again on a registered host
- **THEN** Forgejo still lists one runner for the host and nothing on the host changes

### Requirement: Rules for runners on other hosts
A runner registered to this Forgejo on any other host SHALL run jobs only in rootless containers, never directly on the host, because agents push branches in the same repositories and any workflow there can name any label. A runner serving the `llm-local` label SHALL have capacity 1.

#### Scenario: Agent workflow targets a workstation runner
- **WHEN** a workflow on an `agent/*` branch names `runs-on: llm-local`
- **THEN** the job runs inside a rootless container on that runner and cannot touch the workstation's files outside its workspace

#### Scenario: Second local-model job
- **WHEN** an `llm-local` job is running and another one is queued
- **THEN** the second waits until the first has finished
