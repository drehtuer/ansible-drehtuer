# Tasks

## 1. Implement

- [x] 1.1 Find an init-enabled Ubuntu 26.04 image that runs systemd as PID 1 under molecule's docker driver: `geerlingguy/docker-ubuntu2604-ansible:latest` (amd64 and arm64).
- [x] 1.2 Switch the image in all seven `roles/*/molecule/default/molecule.yml` and update their comments.
- [x] 1.3 Decide whether to pin it by digest for Renovate; if so, add the pin and confirm Renovate's custom manager or the docker manager picks it up. Pinned as `name:latest@digest`, with a regex custom manager and one group for all seven; the regex was checked against all seven files, but Renovate itself has not run on it yet - the first Renovate run after merge confirms it.
- [x] 1.4 Update the image name in `doc/TESTING.adoc`.
- [x] 1.5 Run `invoke lint`.

## 2. Verify

- [x] 2.1 `invoke test-molecule` passes for all seven roles in the Dev Container.
- [x] 2.2 In the `sshd` scenario, `sshd -T` inside the container lists `mlkem768x25519-sha256` first: `mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com`, 2026-12-21.
- [x] 2.3 The *Molecule* jobs of `.github/workflows/test.yml` pass on the pull request and on `main`: all seven green on the pull request (run 50873412950) and on `main` at `bebcac7`, 2026-12-21.
