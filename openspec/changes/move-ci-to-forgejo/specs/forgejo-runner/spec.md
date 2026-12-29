## ADDED Requirements

### Requirement: Molecule has a runner of its own
The host SHALL run a second runner that serves only the label `molecule`. It SHALL have its own system user (in neither `docker` nor `sudo`), subordinate id ranges, home, configuration, vaulted registration secret and capped slice, and SHALL share none of them with the first runner. It SHALL have no job cache.

#### Scenario: Separate accounts
- **WHEN** the role has converged
- **THEN** Forgejo lists the molecule runner as one of its own, and neither its user nor the first runner's can read the other's home or registration secret

### Requirement: The Claude review has a runner of its own
The host SHALL run a third runner that serves only the label `claude`, registered for ansible-forgejo alone, so that a review does not wait for the jobs of a pull request. It SHALL have its own system user, subordinate id ranges, home, configuration, vaulted registration secret and capped slice, SHALL run unprivileged job containers, and SHALL have no job cache.

#### Scenario: Review while the other runners are full
- **WHEN** a `claude` job of ansible-forgejo is queued while the first runner runs as many `build` jobs as it may and more are waiting
- **THEN** the `claude` job starts without waiting for any of them

#### Scenario: Another repository names the label
- **WHEN** a workflow in another repository of the owner has a job with `runs-on: claude`
- **THEN** the job stays queued and does not hold up a review

### Requirement: Runners serve only the owner's repositories
Every runner SHALL be registered for the owner or for one of the owner's repositories, never for the whole instance, because any account can switch Actions on in a repository of its own, a fork included, and run workflows there without approval. The role SHALL refuse to run when a runner has no scope.

#### Scenario: Workflow in the agent's fork
- **WHEN** `agent` enables Actions in its fork and pushes a workflow with `runs-on: build`
- **THEN** the job stays queued and no runner takes it

### Requirement: A privileged runner is registered for single repositories
A runner whose job containers are privileged SHALL be registered with a repository scope, never for the whole instance or an owner, because a runner declares its own labels and a stolen registration could otherwise take jobs that hold other repositories' secrets. The role SHALL refuse to run when such a runner has no repository scope.

#### Scenario: Stolen registration
- **WHEN** a runner with the molecule registration declares the label `claude` and a job for `claude` is queued in ansible-forgejo
- **THEN** Forgejo does not give it that job

#### Scenario: Scope missing
- **WHEN** a runner is configured as privileged without a repository scope
- **THEN** the role fails before it changes anything

#### Scenario: Repository does not exist yet
- **WHEN** the role runs while Forgejo has no repository of the runner's scope
- **THEN** the runner is set up but not started, the run says so and succeeds, and the other runners are unaffected

## MODIFIED Requirements

### Requirement: Job containers are not privileged
Job containers SHALL run unprivileged, except on the `molecule` runner, where they are privileged inside the user namespace of that runner's own account. On every runner they SHALL NOT have a container-engine socket mounted, and SHALL NOT be allowed to mount host paths beyond what the runner itself provides for the job workspace.

#### Scenario: Job inspects its environment
- **WHEN** a `build` or `claude` job lists `/var/run` and its capabilities
- **THEN** no `docker.sock` or `podman.sock` is present and the container is not privileged

#### Scenario: Workflow asks for more
- **WHEN** a workflow on the `build` runner sets `container.volumes` to a host path or `container.options` to `--privileged`
- **THEN** the runner ignores both, and the job runs unprivileged and without the path

#### Scenario: Molecule job inspects the host
- **WHEN** a `molecule` job tries to read a disk of the host, to change a kernel setting, or to connect to a service on the host's loopback
- **THEN** each attempt is refused

### Requirement: Labels and images
The first runner on the host SHALL register only the label `build`, the second only `molecule` and the third only `claude`. Each label SHALL be mapped to a container image pinned by digest (the shared `ansible` image by default), and no runner SHALL register a label that executes jobs directly on the host.

#### Scenario: Registered labels
- **WHEN** the runners are listed in Forgejo
- **THEN** one has `build`, one `molecule` and one `claude`, and none of the labels maps to host execution

### Requirement: Dedicated unprivileged user
Each runner SHALL run as a system user of its own (`runner` for the first), which SHALL NOT be in the `docker` or `sudo` group, SHALL have its own `/etc/subuid` and `/etc/subgid` ranges that overlap no other account's, and SHALL have lingering enabled so its user services run without a login.

#### Scenario: Group membership
- **WHEN** the role has converged
- **THEN** for each runner's user, `id` lists neither `docker` nor `sudo`, and `loginctl show-user <user> -p Linger` reports `yes`

### Requirement: Jobs run in rootless Podman, never on the system Docker
Each runner SHALL start job containers through its own user's Podman socket (`/run/user/<uid>/podman/podman.sock`) and SHALL NOT be given the system Docker socket, which runs the host's other containers and amounts to root on the host. Rootless Podman SHALL work under Ubuntu's unprivileged user-namespace restriction without that restriction being switched off host-wide.

#### Scenario: Runner configuration
- **WHEN** a runner's configuration is read
- **THEN** the service's `DOCKER_HOST` is the Podman socket of that runner's user, the configuration's `container.docker_host` is `-` (a socket named there would be mounted into every job), and `/var/run/docker.sock` appears nowhere

#### Scenario: Userns restriction stays on
- **WHEN** the role has converged
- **THEN** `kernel.apparmor_restrict_unprivileged_userns` keeps its distribution value and a test job still starts its container

### Requirement: Capacity
Each runner SHALL run at most its configured `capacity` of jobs at once (on production 3 for the first runner, 4 for the molecule runner and 1 for the review's), so one job waiting on a slow remote service does not block every build.

#### Scenario: Four jobs queued
- **WHEN** four `build` jobs are queued on production
- **THEN** three run at the same time and the fourth waits

### Requirement: Resource caps
The slice of each runner's user (`user-<uid>.slice`), which holds that runner and every job container it starts, SHALL be capped with `MemoryMax`, `MemorySwapMax` and `CPUQuota` from that runner's `limits`, so compiling cannot starve mail, Nextcloud or DNS.

#### Scenario: A job exhausts memory
- **WHEN** a job allocates beyond the slice's `MemoryMax`
- **THEN** the kernel kills processes inside the slice and no service outside it is affected

### Requirement: Job cache reachable from jobs only
A runner's built-in cache for `actions/cache` listens on every address and offers no setting for it, so for a runner that has one, its two ports (cache server and proxy) SHALL be fixed, jobs SHALL be given the tunnel address to reach it at, and the role SHALL refuse to run while the firewall's allow-list holds either port. Local jobs then reach it, and WireGuard peers and the internet do not.

#### Scenario: Peer probes the cache port
- **WHEN** a WireGuard peer connects to the cache port on `10.7.0.1`
- **THEN** the firewall refuses the connection while local jobs keep using the cache

#### Scenario: Cache port opened by mistake
- **WHEN** `firewall.rules.tcp` holds one of the cache ports
- **THEN** the role fails before it changes anything

### Requirement: Registration secret is vaulted and stable
Each runner SHALL be registered with Forgejo offline, using a vaulted secret of its own of 40 hex digits whose first 16 identify the runner. The secret SHALL reach the runner as a file readable by root and that runner's group only, SHALL NOT appear in the runner's configuration, on a command line or in a log, and re-running the role SHALL NOT register any runner a second time.

#### Scenario: Re-run
- **WHEN** the role runs again on a registered host
- **THEN** Forgejo still lists each of the host's runners once and nothing on the host changes
