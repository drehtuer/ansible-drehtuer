# docker Specification

## Purpose

Provide the Docker engine and Compose that other roles' container stacks run on, configured so container logs cannot fill the disk and containers survive a daemon restart.

## Requirements

### Requirement: Docker engine with Buildx and Compose
The role SHALL install `docker.io`, `docker-buildx`, `docker-compose-v2` and `pigz` without recommends, and SHALL keep the `docker` and `containerd` services enabled and started. Buildx SHALL stay installed even while no role builds an image, since it is part of Docker's own packaging and is what `community.docker.docker_image_build` would drive.

#### Scenario: Fresh host
- **WHEN** the role runs on a host without Docker
- **THEN** `docker compose` and `docker buildx` are available and both `docker` and `containerd` are running and enabled

### Requirement: Container logs are rotated
The role SHALL write `/etc/docker/daemon.json` from `docker.daemon`, setting the `json-file` log driver with `max-size` 10m and `max-file` 3, because the driver rotates nothing by default and container logs otherwise grow until the disk is full.

#### Scenario: Long-running container
- **WHEN** a container writes more than 30 MB of log output
- **THEN** at most three log files of 10 MB each are kept for it

### Requirement: Containers survive a daemon restart
`daemon.json` SHALL set `live-restore` from `docker.daemon.live_restore` (true), so containers keep running while the daemon restarts, including the restart the `firewall` role triggers on every rules change.

#### Scenario: Firewall reload restarts Docker
- **WHEN** the firewall role reloads its rules and restarts Docker
- **THEN** running containers keep running

### Requirement: Daemon changes restart Docker
When the rendered `daemon.json` changes, the role SHALL reload systemd and restart Docker.

#### Scenario: Log options changed in the inventory
- **WHEN** `docker.daemon.log_opts` changes
- **THEN** `daemon.json` is rewritten and the `docker` service is restarted

### Requirement: Docker group access is granted elsewhere
The role SHALL NOT manage membership of the `docker` group. Access SHALL be granted by listing `docker` in `users.users[].groups`, so that one role is authoritative for supplementary groups.

#### Scenario: Granting a user Docker access
- **WHEN** an operator wants a user to run `docker`
- **THEN** the change is made in the `users` inventory, and the docker role leaves group membership untouched

### Requirement: Published container ports need a firewall entry
A container port published on a public address SHALL be reachable only when it is listed in `firewall.docker.published`, because `INPUT` does not apply to container traffic and `DOCKER-USER` drops unlisted ports. A port that only nginx needs SHALL be published on `127.0.0.1` instead, which never arrives on the WAN interface and needs no entry; host networking is the third option.

#### Scenario: Unlisted published port
- **GIVEN** a container publishes a port on `0.0.0.0` that is not in `firewall.docker.published`
- **WHEN** a remote host connects to it
- **THEN** the connection is dropped

#### Scenario: Loopback-published port
- **WHEN** a container publishes a port on `127.0.0.1` for nginx to proxy
- **THEN** nginx reaches it and no firewall entry is needed
