# Tasks

## 1. Role skeleton and pin

- [x] 1.1 Create `roles/forgejo_runner` (`defaults/main.yml`, `meta/argument_specs.yml`, `tasks/main.yml`, `handlers/main.yml`, `templates/`) with:
  - `forgejo_runner.version` and its sha256 under a `# renovate:` comment;
  - `forgejo_runner.capacity`, `forgejo_runner.labels` and `forgejo_runner.limits`;
  - the cache port.

  Verify: `ansible-lint roles/forgejo_runner` passes.
- [x] 1.2 Add the pin to `.github/renovate.json5` (forgejo-runner releases on `code.forgejo.org/forgejo/runner`) and its upstream `.sha256` source to `tests/check_pins.py`. Verify: `invoke check-pins` passes, and fails on an altered checksum.
- [x] 1.3 Add inventory keys to `inventories/group_vars/production/forgejo_runner.yml`, `inventories/group_vars/testlab/forgejo_runner.yml` and `inventories/test/group_vars/all/forgejo_runner.yml`, with a vaulted registration secret per environment. The test copy is a throwaway value, repetitive enough that gitleaks does not take it for a secret. Verify: `invoke lint` passes, and `gitleaks git --redact` in the Dev Container reports nothing; `invoke lint` does not run gitleaks, so the `security.yml` run on the pull request is the final check.

## 2. User, Podman and limits

- [x] 2.1 Create the system user `runner` (not in `docker` or `sudo`) with `/etc/subuid` and `/etc/subgid` ranges, install `podman` and `uidmap` without recommends, and enable lingering. Verify: `id runner` and `loginctl show-user runner -p Linger` on the lab.
- [x] 2.2 Enable `podman.socket` as a user service of `runner`. Verify: `sudo -u runner XDG_RUNTIME_DIR=/run/user/<uid> podman info` reports `rootless: true`.
- [x] 2.3 Check on the lab that a rootless container starts while `kernel.apparmor_restrict_unprivileged_userns` keeps its distribution value. Record the result in `design.md`; if it fails, stop and settle the approach before continuing.
- [x] 2.4 Write the `user-<uid>.slice` drop-in with `MemoryMax` and `CPUQuota` from `forgejo_runner.limits`. Verify: `systemctl show user-<uid>.slice -p MemoryMax -p CPUQuotaPerSecUSec` shows the inventory values.

## 3. Runner service and registration

- [x] 3.1 Install the binary after checksum verification, failing on a mismatch before replacing it. Template the runner configuration with:
  - the `runner` user's Podman socket as `DOCKER_HOST` in the unit, and `container.docker_host: "-"`, since a socket named there is mounted into every job;
  - no socket mounted into jobs and no privileged containers;
  - no extra valid volumes;
  - labels mapped to the digest-pinned `ansible` image;
  - capacity;
  - fixed ports for the cache server and its proxy, neither in the firewall's allow-list, and `10.7.0.1` as the address jobs are given (the bind address cannot be set).

  Run it as a user service of `runner` with `Restart=always` and `RestartSec=10s`, so it retries while the tunnel is down. Verify: `invoke test-static` renders the configuration, and it contains neither `docker.sock` nor a `host` label.
- [x] 3.2 Register the runner with the vaulted pre-shared secret (`forgejo forgejo-cli actions register --secret-stdin` on the Forgejo host, `server.connections` with a token file on the runner host; `create-runner-file` is deprecated in v13). Verify: a second run changes nothing, and Forgejo lists exactly one runner for the host.
- [x] 3.3 Add `playbooks/forgejo_runner.yml` and import it into the `site-*.yml` stage after `forgejo`. Verify: `invoke lint` passes.
- [x] 3.4 Document the runner, the labels and the contract for runners on other hosts in the documentation included from `README.adoc`. Verify: `invoke docs` builds without warnings.
- [x] 3.5 Run `invoke lint` and `invoke test-static`.
- [ ] 3.6 Once the repository for `Cthugha`'s setup is chosen, link it from `doc/FORGEJO.adoc`.

## 4. Verify on the lab

Done on `hastur` instead of `yuggoth` (2026-12-25), which another deployment was using; both run production's release.

- [x] 4.1 Deploy to `yuggoth` with `invoke run-playbook --playbook=playbooks/forgejo_runner.yml --hosts=yuggoth`, against the lab Forgejo from `add-forgejo`. Verify: the runner shows as online with labels `build` and `claude`.
- [x] 4.2 Run a test workflow on `build` that:
  - clones from `https://git.<lab domain>/`, which must succeed;
  - connects to `127.0.0.1:5432` and `127.0.0.1:6379`, which must fail;
  - lists `/var/run` for an engine socket, which must be absent;
  - uses `actions/cache` twice, where the second run must hit the cache.
- [x] 4.3 From a WireGuard peer of the lab host, connect to the cache port on the tunnel address. Verify: refused.
- [x] 4.4 Queue three `build` jobs. Verify: two run at once and the third waits. Run a job that allocates beyond `MemoryMax`, and verify it is killed while the host's other services stay up.

## 5. Verify on production

- [x] 5.1 Deploy to `carcosa` with `--hosts=production`. Verify: the runner is online with labels `build` and `claude`, capacity 2.
- [x] 5.2 (2026-12-27, the first push of `main`: 20 jobs in 40 minutes, load up to 14.7, the disks up to 98 % busy, never less than 57 GB of memory available. No probe of the websites, Nextcloud, DNS, SMTP or IMAP failed. The slowest answer was 3.9 s from Nextcloud, which had peaks of 3 s in the day before as well; mail stayed below 0.5 s and DNS below 0.02 s) Repeat the test workflow from 4.2 against `https://git.drehtuer.net/`, and confirm that mail, Nextcloud and DNS answer normally during a full build (watch Grafana).
- [ ] 5.3 Once `Cthugha`'s runner is registered from its own repository:
  - run an `llm-local` job that calls the model server and returns its answer;
  - queue a second one, which must wait for the first;
  - queue one while `Cthugha` is off, which must run once it is back within the abandoned-job timeout.

- [ ] 5.4 (lab half done on `hastur`: online within seconds of the tunnel, queued jobs ran; on `carcosa`, after its reboot of 2026-12-26, the runner got a 502 from Forgejo, was restarted by systemd and came online 40 seconds after the tunnel. Still to do there: a queued job) With `add-forgejo` task 7.4's reboot, check the runner too: on the lab first, stop `wg-quick@wg0`, restart the runner, then start the tunnel. Verify: the runner retries, comes online within a minute of the tunnel, and a queued job then runs.

## Workflow follow-up

- Archive the change (`openspec archive add-forgejo-runners`) once group 5 is verified.
