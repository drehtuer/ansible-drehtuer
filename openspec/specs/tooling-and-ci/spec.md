# tooling-and-ci Specification

## Purpose

Defines the development and CI environment: one shared build container, a toolchain locked in the repository, `invoke` as the entry point, linting that is enforced in three places, and the automated quality, security and dependency checks that run on GitHub.

## Requirements

### Requirement: One container for development and CI
The Dev Container SHALL be the shared `ansible` build container (github.com/drehtuer/BuildContainers) plus a thin layer adding only `wireguard-tools`, `qrencode` and `keepassxc-cli`, and every CI job that runs a repository check SHALL run in the same `ansible` image, pinned by the same digest as `.devcontainer/Dockerfile`.

#### Scenario: Reproducing a CI failure
- **WHEN** a check fails in CI
- **THEN** running the same `invoke` task in the Dev Container uses the same image and the same tool versions

#### Scenario: Image update
- **WHEN** a new build container digest is published
- **THEN** one Renovate pull request moves the digest in `.devcontainer/Dockerfile` and in every workflow's `container:` together

### Requirement: Toolchain locked in the repository
Tool versions SHALL come from lock files in the repository, installed the same way in the Dev Container and in CI: `pyproject.toml` + `uv.lock` (ansible-core, ansible-lint, yamllint, ruff, shellcheck, actionlint, zizmor, prek, molecule, invoke, badkeys) via `uv sync --frozen --no-build`, `requirements.yml` (the Ansible collections) into `~/.ansible/collections`, and `package.json` + `package-lock.json` (Antora, OpenSpec) via `npm ci`.

#### Scenario: Wheels only
- **WHEN** `uv sync --frozen --no-build` installs the Python toolchain
- **THEN** every package is installed from a wheel, except `actionlint-py`, the one package `pyproject.toml` allows to build because it ships no wheel

#### Scenario: Ansible Galaxy is down
- **WHEN** the collections are installed while galaxy.ansible.com does not answer
- **THEN** the install succeeds, since every collection and every dependency of one is listed in `requirements.yml` with a GitHub source

#### Scenario: Tool missing
- **WHEN** an `invoke` task needs a tool that is not installed
- **THEN** it exits with a hint to run `uv sync --frozen --no-build && npm ci` in the Dev Container

### Requirement: Python follows the build container
The Python interpreter SHALL be the build container's (Ubuntu 26.04's python3.14), named in `.python-version`, and SHALL be moved only with the image, by hand; Renovate SHALL NOT propose a newer `.python-version`.

#### Scenario: A new Python release
- **WHEN** upstream publishes a newer Python
- **THEN** no Renovate pull request is opened for `.python-version`

### Requirement: Restricted container user
The container user SHALL be `builder`, with a single `sudo` rule, `sudo host-access`, which grants access to the host's Docker socket and `/dev/kvm` at container start. Tools SHALL come from the image, the thin layer or a lock file, never from an `apt-get install` in a running container.

#### Scenario: Molecule in the Dev Container
- **WHEN** the container starts
- **THEN** `postStartCommand` runs `sudo host-access` and new shells can reach the host's Docker daemon without `sudo docker`

### Requirement: invoke is the entry point
`tasks.py` (python-invoke) SHALL be the documented way to run Ansible and every check, supplying the inventory, vault and become flags consistently. It SHALL provide at least `ping`, `run-playbook`, `login`, `clean`, `install-hooks`, `lint` and its `lint-*` parts, `test-static`, `test-alerts`, `test-molecule`, `test`, `check-drift`, `check-pins`, `check-deps`, `check-ssh-keys` and `docs`.

#### Scenario: Log hygiene
- **WHEN** `ping`, `run-playbook`, `test-static`, `test-alerts`, `test-molecule`, `test` or `check-drift` starts
- **THEN** `clean` runs first and empties `log/*.log`

### Requirement: Enforced linting
The whole repository SHALL pass `yamllint --strict`, `ansible-lint` at the `production` profile, `ruff` check and format, `shellcheck` at its default severity, `actionlint`, `zizmor --offline`, the prek hygiene hooks of `.pre-commit-config.yaml`, `asciidoctor` with `--failure-level=WARN`, and `openspec validate --all --strict`. A finding SHALL be fixed in the code; a rule SHALL only be relaxed where it is wrong for this repository, with the reason stated next to the suppression or setting.

#### Scenario: Running all linters
- **WHEN** `invoke lint` runs
- **THEN** every linter above runs and the task fails if any reports a finding

#### Scenario: Automatic fixes
- **WHEN** `invoke lint --fix` runs
- **THEN** the linters that can fix findings themselves apply them, and the others run unchanged

### Requirement: Shared linter configuration
`.editorconfig`, `.yamllint`, `.ansible-lint`, `ruff.toml` and `.pre-commit-config.yaml` SHALL be written by ansible-github and changed there, not in this repository. What differs for this repository SHALL be one of its settings in ansible-github.

#### Scenario: A rule that differs here
- **WHEN** this repository needs another value than the shared one, such as two spaces in shell scripts
- **THEN** it is set in this repository's settings in ansible-github, and the next run writes it into the file here

### Requirement: Linting runs in three places
The same checks, the security checks of `lint-security` included, SHALL run through `invoke lint`, through the `.githooks/pre-commit` hook on staged files (enabled per clone with `invoke install-hooks`), and in `.github/workflows/lint.yml` on pushes to `main` and on pull requests. A commit made on the host SHALL re-run the hook inside the Dev Container.

#### Scenario: Commit from the host
- **WHEN** a commit is made on the host with the hooks enabled
- **THEN** the hook re-executes itself in the Dev Container and lints the staged files there

#### Scenario: Staged role task with a finding
- **WHEN** a staged role task contains an Opengrep finding
- **THEN** the hook rejects the commit, as CI would reject the pull request

### Requirement: Shell script selection
`shellcheck` SHALL check tracked `*.sh` files and tracked extension-less files whose first line is a sh/bash shebang, and SHALL NOT check `*.sh.j2` templates. The selection rule SHALL be written identically in `tasks.py`, `.githooks/pre-commit` and `.github/workflows/lint.yml`.

#### Scenario: The git hook itself
- **WHEN** shell scripts are linted
- **THEN** `.githooks/pre-commit` is included and every `*.sh.j2` is skipped

### Requirement: CI has no vault password
CI SHALL never hold the vault password. Jobs that load Ansible SHALL point `ANSIBLE_VAULT_PASSWORD_FILE` at a placeholder file, which suffices because no CI job decrypts a vaulted value.

#### Scenario: Linting vaulted inventory
- **WHEN** ansible-lint runs in CI over inventories containing `!vault` values
- **THEN** it passes without decrypting them

### Requirement: Hardened workflows
Every action SHALL be pinned to a full commit SHA with its release as a comment, every `actions/checkout` SHALL set `persist-credentials: false`, the workflow-level `permissions:` SHALL be `contents: read` with any wider permission named on the job, and every `zizmor` audit SHALL stay on; an inline `# zizmor: ignore[...]` SHALL carry its reason.

#### Scenario: Adding an action
- **WHEN** a workflow gains a `uses:` by tag
- **THEN** `zizmor` fails until it is pinned to the tag's commit SHA with `# vX.Y.Z`

### Requirement: Static analysis by SonarQube Cloud
`.github/workflows/sonar.yml` SHALL scan `main` and every non-fork pull request with SonarQube Cloud, configured by `sonar-project.properties`, and SHALL wait for the quality gate so a rejected report or a failed gate fails the check. Coverage SHALL be excluded, since no test layer produces a report.

#### Scenario: Pull request from a fork
- **WHEN** a pull request comes from a fork
- **THEN** the scan is skipped, since the fork gets no `SONAR_TOKEN`

### Requirement: File modes are reviewed, not ignored
A file a role deploys with a credential in it SHALL NOT be world-readable. Ordinary `0644`/`0755` modes SHALL be marked `# NOSONAR` inline one by one, so each new `mode:` line is flagged until someone has checked whether the file holds a credential. A repository Opengrep rule SHALL report every such mode without the marker, so the convention holds on pull requests without SonarQube Cloud.

#### Scenario: Credential-bearing files
- **WHEN** the nginx htpasswd files and `prometheus.yml` are deployed
- **THEN** they are `0640` with group `www-data` and `prometheus` respectively

#### Scenario: New world-readable mode
- **WHEN** a pull request adds `mode: "0644"` without the `# NOSONAR` marker
- **THEN** the pull request gate fails on that line

### Requirement: Secret scanning of the whole history
`.github/workflows/security.yml` SHALL run `gitleaks git --redact` over a full-depth checkout on pushes to `main`, pull requests, weekly and on demand. Exceptions SHALL live in `.gitleaks.toml` as exact values with their reasons, never as paths or disabled rules.

#### Scenario: A new fake secret
- **WHEN** a throwaway secret is added to `inventories/test/` or `group_vars/testlab/`
- **THEN** gitleaks reports it until that exact value is allowlisted in `.gitleaks.toml` with a comment

#### Scenario: A real secret is committed
- **WHEN** gitleaks finds a real secret
- **THEN** the secret is rotated, since removing it from `main` does not remove it from the scanned history

### Requirement: SSH public key policy
The security workflow and `invoke check-ssh-keys` SHALL extract every SSH public key from the tracked plain-text files under `inventories/` (`tests/extract-ssh-keys.sh`, failing when it finds none) and check them with `tests/check-ssh-keys.sh`: Ed25519 or ECDSA (FIDO variants included) or RSA of at least 3072 bits, and absent from the `badkeys` blocklist refreshed on every run. Keys SHALL be named by their file only, and CI SHALL NOT decrypt vaulted files.

#### Scenario: Weekly run
- **WHEN** the scheduled run finds a key that a newly published leak list contains
- **THEN** the job fails although the repository did not change

### Requirement: Production SSH keys are checked locally
`invoke check-ssh-keys` SHALL apply the same policy to the keys in vaulted inventory files, those that can log in to `carcosa` among them. It SHALL fail when such a file does not decrypt or none of them holds a key. Of the decrypted content, only the public keys SHALL be written to disk.

#### Scenario: A production key appears on a leak list
- **WHEN** a key authorized on `carcosa` is on a compromised-key list and `invoke check-ssh-keys` runs
- **THEN** the check fails and names the vaulted file the key came from

#### Scenario: No vault password
- **WHEN** `invoke check-ssh-keys` runs without the vault password
- **THEN** it fails instead of passing on the plain-text keys alone

### Requirement: Renovate watches every pin
Renovate (`.github/renovate.json5`) SHALL watch every pinned version and open one pull request per dependency, moving all copies of a pin (role defaults, `production`, `testlab`, `inventories/test`) together. It reads container image `image`/`tag`/`digest` triples, `# renovate:` markers, `uv.lock`, `package-lock.json`, `requirements.yml`, the build container digest, GitHub Actions and `.pre-commit-config.yaml`. It informs and never deploys.

#### Scenario: Valheim mods
- **WHEN** a Valheim mod is released on Thunderstore
- **THEN** Renovate does not propose it; `invoke valheim-mods` checks those pins instead

#### Scenario: Nextcloud major versions
- **WHEN** more than one Nextcloud major is available
- **THEN** each major comes as its own pull request, since the role refuses to skip one

#### Scenario: Held collection
- **WHEN** `requirements.yml` is read after MariaDB was removed
- **THEN** it lists no MariaDB collection (`ansible.mariadb`, `community.mysql`), and Renovate's configuration holds no rule keeping a collection back

### Requirement: Pinned checksums are checked against upstream
`invoke check-pins` (`tests/check_pins.py`) SHALL compare every checksum next to a `# renovate:` pinned version with the one upstream publishes for that version, and fail on a mismatch or on a checksum it has no upstream source for. CI SHALL run it as its own job on every push and pull request.

#### Scenario: Renovate bumps Prometheus
- **WHEN** a Renovate pull request moves a version but not its checksum
- **THEN** the *Pinned checksums* check fails, naming the file, line and the URL to take the correct value from

### Requirement: Security checks over the whole repository
`invoke lint` SHALL run, as `lint-security`, Opengrep with the rule files kept in the repository, and as `lint-python` ruff with the `S` (flake8-bandit) and `C90` (mccabe) rule sets selected in `ruff.toml`. The whole repository SHALL pass them, like every other linter: a finding is fixed in the code or suppressed inline with its reason.

#### Scenario: Shell injection in a helper script
- **WHEN** a tracked Python file calls `subprocess.run(..., shell=True)` without a suppression
- **THEN** `invoke lint` fails on ruff's `S602` finding

#### Scenario: Insecure download in a role
- **WHEN** a role task downloads over plain HTTP or with certificate validation turned off
- **THEN** `invoke lint` fails on the repository's own Opengrep rule for it

### Requirement: Opengrep rules are read from the repository
Opengrep SHALL scan only with rule files tracked in the repository - a curated copy of public registry rules and the repository's own rules - and SHALL NOT fetch rules at scan time, so a scan's result changes only with a commit. The copy SHALL come from a source whose licence allows redistribution, and SHALL carry that licence. Each of the repository's own rules SHALL have a test that `lint-security` runs.

#### Scenario: Registry publishes a new rule
- **WHEN** the registry adds or changes a rule
- **THEN** no scan reports it until a commit updates the repository's copy

### Requirement: Pull request gate on added lines
On every pull request, a check SHALL collect the findings of ruff and Opengrep, fail when any finding is on a line the pull request adds, and post each such finding as a review comment on its line. Findings on lines the pull request does not add SHALL NOT fail this check. Merging into `main` SHALL require it.

#### Scenario: New finding in changed code
- **WHEN** a pull request adds a line that Opengrep reports
- **THEN** the check fails, a review comment names the rule on that line, and the pull request cannot be merged

#### Scenario: Finding in untouched code
- **WHEN** a finding exists only on lines the pull request does not change
- **THEN** this check does not fail because of it

### Requirement: Updates to a security check are gated on the whole repository
A pull request that changes the pinned version or the rule files of a security check SHALL fail until the whole repository passes the updated check, so a new rule cannot reach `main` with findings in code no later pull request touches.

#### Scenario: New rule reports old code
- **WHEN** a pull request moves the build image to another Opengrep release, or updates the rule files, and existing code is then reported
- **THEN** the pull request fails until those findings are fixed or suppressed with a reason

### Requirement: Suppressions carry their reason
Every inline suppression of a security finding - `# noqa: S…` for ruff, `# nosemgrep: <rule-id>` for Opengrep - SHALL carry its reason on the same line. A repository Opengrep rule SHALL report a suppression that has none.

#### Scenario: Bare suppression
- **WHEN** a line is suppressed with `# noqa: S603` and nothing after it
- **THEN** the repository's own Opengrep rule reports it and `invoke lint` fails

### Requirement: Dependency vulnerabilities introduced by a pull request
OSV-Scanner SHALL scan `uv.lock` and `package-lock.json` at a pull request's base and at its head, and the check SHALL fail only on vulnerabilities found at the head and not at the base. `invoke check-deps` SHALL run the same comparison locally; it needs the network, like `check-pins`, and is not part of `invoke lint`.

#### Scenario: Pull request adds a vulnerable version
- **WHEN** a pull request moves a package in `uv.lock` to a version with a known vulnerability
- **THEN** the dependency check fails and names the advisory

#### Scenario: Advisory published for an existing pin
- **WHEN** an advisory is published for a version already on `main`
- **THEN** pull requests that do not change that pin still pass, and Renovate's vulnerability alert reports it instead

### Requirement: Non-Python security tools are pinned
Opengrep, OSV-Scanner and reviewdog, which are not Python packages, SHALL come with the shared build image, which installs them at a pinned version verified against a checksum. The Dev Container and CI SHALL use the same image digest, and Renovate SHALL watch it.

#### Scenario: New Opengrep release
- **WHEN** a build image with a new Opengrep release is published
- **THEN** one Renovate pull request moves the digest everywhere, and that pull request is gated on the whole repository
