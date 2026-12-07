# Tasks

## 1. Implement

- [ ] 1.1 Find an init-enabled Ubuntu 26.04 image that runs systemd as PID 1 under molecule's docker driver.
- [ ] 1.2 Switch the image in all seven `roles/*/molecule/default/molecule.yml` and update their comments.
- [ ] 1.3 Decide whether to pin it by digest for Renovate; if so, add the pin and confirm Renovate's custom manager or the docker manager picks it up.
- [ ] 1.4 Update the image name in `doc/TESTING.adoc`.
- [ ] 1.5 Run `invoke lint`.

## 2. Verify

- [ ] 2.1 `invoke test-molecule` passes for all seven roles in the Dev Container.
- [ ] 2.2 In the `sshd` scenario, `sshd -T` inside the container lists `mlkem768x25519-sha256` first.
- [ ] 2.3 The *Molecule* jobs of `.github/workflows/test.yml` pass on the pull request and on `main`.
