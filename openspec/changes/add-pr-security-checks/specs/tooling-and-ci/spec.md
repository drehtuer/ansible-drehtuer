## ADDED Requirements

### Requirement: Security checks over the whole repository
`invoke lint` SHALL run, as `lint-security`, ruff with the `S` (flake8-bandit) and `C90` (mccabe) rule sets selected in `pyproject.toml`, Checkov with the Ansible framework, and Opengrep with the repository's own rule files. The whole repository SHALL pass them, like every other linter: a finding is fixed in the code or suppressed inline with its reason.

#### Scenario: Shell injection in a helper script
- **WHEN** a tracked Python file calls `subprocess.run(..., shell=True)` without a suppression
- **THEN** `invoke lint` fails on ruff's `S602` finding

#### Scenario: Insecure download in a role
- **WHEN** a role task downloads over plain HTTP or with certificate validation turned off
- **THEN** `invoke lint` fails on the Checkov finding for that task

### Requirement: Opengrep rules are read from the repository
Opengrep SHALL scan only with rule files tracked in the repository - a curated copy of Semgrep registry rules and the repository's own rules - and SHALL NOT fetch rules at scan time, so a scan's result changes only with a commit.

#### Scenario: Registry publishes a new rule
- **WHEN** the Semgrep registry adds or changes a rule
- **THEN** no scan reports it until a commit updates the repository's copy

### Requirement: Pull request gate on added lines
On every pull request, a check SHALL collect the findings of ruff, Checkov and Opengrep, fail when any finding is on a line the pull request adds, and post each such finding as a review comment on its line. Findings on lines the pull request does not add SHALL NOT fail this check. Merging into `main` SHALL require it.

#### Scenario: New finding in changed code
- **WHEN** a pull request adds a line that Checkov reports
- **THEN** the check fails, a review comment names the rule on that line, and the pull request cannot be merged

#### Scenario: Finding in untouched code
- **WHEN** a finding exists only on lines the pull request does not change
- **THEN** this check does not fail because of it

### Requirement: Updates to a security check are gated on the whole repository
A pull request that changes the pinned version or the rule files of a security check SHALL fail until the whole repository passes the updated check, so a new rule cannot reach `main` with findings in code no later pull request touches.

#### Scenario: Renovate bumps Checkov
- **WHEN** a Renovate pull request moves Checkov to a release whose new rule reports existing code
- **THEN** the pull request fails until those findings are fixed or suppressed with a reason

### Requirement: Suppressions carry their reason
Every inline suppression of a security finding - `# noqa: S…` for ruff, `# nosemgrep: <rule-id>` for Opengrep, `#checkov:skip=<id>:<reason>` for Checkov - SHALL carry its reason on the same line. A repository Opengrep rule SHALL report a suppression that has none.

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
Opengrep, OSV-Scanner and reviewdog, which are not Python packages, SHALL be installed at a pinned version verified against a checksum, the same version in the Dev Container and in CI, and Renovate SHALL watch those pins.

#### Scenario: New Opengrep release
- **WHEN** Opengrep publishes a release
- **THEN** one Renovate pull request moves the pin everywhere it is installed, and that pull request is gated on the whole repository

## MODIFIED Requirements

### Requirement: Toolchain locked in the repository
Tool versions SHALL come from lock files in the repository, installed the same way in the Dev Container and in CI: `pyproject.toml` + `uv.lock` (ansible-core, ansible-lint, yamllint, ruff, shellcheck, actionlint, zizmor, prek, molecule, invoke, badkeys, checkov) via `uv sync --frozen --no-build`, `requirements.yml` (the Ansible collections) into `~/.ansible/collections`, and `package.json` + `package-lock.json` (Antora, OpenSpec) via `npm ci`.

#### Scenario: Wheels only
- **WHEN** `uv sync --frozen --no-build` installs the Python toolchain
- **THEN** every package is installed from a wheel, except `actionlint-py`, the one package `pyproject.toml` allows to build because it ships no wheel

#### Scenario: Tool missing
- **WHEN** an `invoke` task needs a tool that is not installed
- **THEN** it exits with a hint to run `uv sync --frozen --no-build && npm ci` in the Dev Container

### Requirement: Linting runs in three places
The same checks, the security checks of `lint-security` included, SHALL run through `invoke lint`, through the `.githooks/pre-commit` hook on staged files (enabled per clone with `invoke install-hooks`), and in `.github/workflows/lint.yml` on pushes to `main` and on pull requests. A commit made on the host SHALL re-run the hook inside the Dev Container.

#### Scenario: Commit from the host
- **WHEN** a commit is made on the host with the hooks enabled
- **THEN** the hook re-executes itself in the Dev Container and lints the staged files there

#### Scenario: Staged role task with a finding
- **WHEN** a staged role task contains a Checkov or Opengrep finding
- **THEN** the hook rejects the commit, as CI would reject the pull request

### Requirement: invoke is the entry point
`tasks.py` (python-invoke) SHALL be the documented way to run Ansible and every check, supplying the inventory, vault and become flags consistently. It SHALL provide at least `ping`, `run-playbook`, `login`, `clean`, `install-hooks`, `lint` and its `lint-*` parts, `test-static`, `test-molecule`, `test`, `check-drift`, `check-pins`, `check-deps`, `check-ssh-keys` and `docs`.

#### Scenario: Log hygiene
- **WHEN** `ping`, `run-playbook`, `test-static`, `test-molecule`, `test` or `check-drift` starts
- **THEN** `clean` runs first and empties `log/*.log`

### Requirement: File modes are reviewed, not ignored
A file a role deploys with a credential in it SHALL NOT be world-readable. Ordinary `0644`/`0755` modes SHALL be marked `# NOSONAR` inline one by one, so each new `mode:` line is flagged until someone has checked whether the file holds a credential. A repository Opengrep rule SHALL report every such mode without the marker, so the convention holds on pull requests without SonarQube Cloud.

#### Scenario: Credential-bearing files
- **WHEN** the nginx htpasswd files and `prometheus.yml` are deployed
- **THEN** they are `0640` with group `www-data` and `prometheus` respectively

#### Scenario: New world-readable mode
- **WHEN** a pull request adds `mode: "0644"` without the `# NOSONAR` marker
- **THEN** the pull request gate fails on that line
