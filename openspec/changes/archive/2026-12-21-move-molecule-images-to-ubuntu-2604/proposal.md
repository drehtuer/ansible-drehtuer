# Move the molecule images to Ubuntu 26.04

## Why

All seven molecule scenarios (`apt`, `cron`, `users`, `sshd`, `time`, `system`, `monitoring`) run in `geerlingguy/docker-ubuntu2404-ansible:latest`, while production runs Ubuntu 26.04. Molecule therefore proves convergence and idempotence on a release no host is meant to run, and the 26.04 branches of the roles (ML-KEM key exchange in `sshd`, the separate `promtool` package in `monitoring`) are never converged in CI.

## What Changes

- Each `roles/<role>/molecule/default/molecule.yml` uses an init-enabled Ubuntu 26.04 image instead of the 24.04 one. First check that `geerlingguy/docker-ubuntu2604-ansible` is published and boots systemd as PID 1 with `privileged: true` and the host cgroup namespace; if it is not, choose another init-enabled 26.04 image (or build one in the shared BuildContainers repository) rather than a plain `ubuntu:26.04`, which does not run systemd.
- The comment in each `molecule.yml` ("a plain ubuntu:24.04 image will not work") and `doc/TESTING.adoc` ("Why the container image matters") name the new image.
- Consider pinning the image by digest so Renovate moves it, as every other container image in the repository is pinned; `:latest` is not reproducible.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: molecule runs on the release production runs.

## Impact

- The seven `molecule.yml` files, `doc/TESTING.adoc`, possibly `.github/renovate.json5` if the image is pinned by digest.
- The `sshd` scenario currently proves the sntrup-only `KexAlgorithms` list converges on 24.04; on 26.04 it proves the ML-KEM branch instead. The 24.04 branch stays covered by the static tests until `drop-dovecot-2-3-template` and the end of 24.04 hosts retire it.
