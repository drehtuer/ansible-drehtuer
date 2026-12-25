## ADDED Requirements

### Requirement: Molecule has a runner of its own
The host SHALL run a second runner that serves only the label `molecule`. It SHALL have its own system user (in neither `docker` nor `sudo`), subordinate id ranges, home, configuration, vaulted registration secret and capped slice, and SHALL share none of them with the first runner. It SHALL have no job cache.

#### Scenario: Two runners
- **WHEN** the role has converged
- **THEN** Forgejo lists two runners for the host, each running under its own user, and neither user can read the other's home or registration secret

#### Scenario: Re-run
- **WHEN** the role runs again
- **THEN** Forgejo still lists the same two runners and nothing on the host changes

### Requirement: A privileged runner is registered for single repositories
A runner whose job containers are privileged SHALL be registered with a repository scope, never for the whole instance or an owner, because a runner declares its own labels and a stolen registration could otherwise take jobs that hold other repositories' secrets. The role SHALL refuse to run when such a runner has no repository scope.

#### Scenario: Stolen registration
- **WHEN** a runner with the molecule registration declares the label `claude` and a job for `claude` is queued in ansible-forgejo
- **THEN** Forgejo does not give it that job

#### Scenario: Scope missing
- **WHEN** a runner is configured as privileged without a repository scope
- **THEN** the role fails before it changes anything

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
The first runner on the host SHALL register the labels `build` and `claude`, and the second only `molecule`. Each label SHALL be mapped to a container image pinned by digest (the shared `ansible` image by default), and neither runner SHALL register a label that executes jobs directly on the host.

#### Scenario: Registered labels
- **WHEN** the runners are listed in Forgejo
- **THEN** one has `build` and `claude`, the other `molecule`, and none of the labels maps to host execution
