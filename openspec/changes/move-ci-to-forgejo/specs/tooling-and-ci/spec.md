## ADDED Requirements

### Requirement: CI runs on Forgejo
The repository's checks SHALL be workflows in `.forgejo/workflows/`, run by the Forgejo runners on `carcosa` (label `build`, and `molecule` for the molecule scenarios). The repository SHALL contain no `.github/workflows/`, and Actions SHALL be disabled on the GitHub mirror, so the mirror runs nothing.

#### Scenario: Push mirrored to GitHub
- **WHEN** a merge to `main` is pushed to the GitHub mirror
- **THEN** no GitHub Actions run starts, and every check ran on Forgejo before the merge

### Requirement: Workflow linters cover the Forgejo workflows
`actionlint` and `zizmor` SHALL check `.forgejo/workflows/` and `.github/actions/`, named explicitly in `tasks.py`, `.githooks/pre-commit` and the lint workflow, since both look in `.github/workflows/` by default. Every runner label a workflow uses SHALL be declared in `.github/actionlint.yaml`.

#### Scenario: A workflow names a new label
- **WHEN** a workflow uses `runs-on: llm-local` and the label is not declared
- **THEN** `invoke lint-workflows` fails on the unknown label

### Requirement: Agents push only agent branches
The Forgejo bot account `agent` SHALL be able to push only branches matching `agent/*`, SHALL NOT be able to merge into `main` or push tags, and SHALL hold no Actions secret of this repository.

#### Scenario: Agent pushes to main
- **WHEN** `agent` pushes a commit to `main`
- **THEN** Forgejo rejects the push

#### Scenario: Agent creates another branch
- **WHEN** `agent` pushes a new branch `fix/x` that adds `.forgejo/workflows/x.yml`
- **THEN** Forgejo rejects the push, because a catch-all protection rule lets only the owner push branches that no other rule names, and no workflow run starts

### Requirement: Gate files are protected from agent pushes
A push to an `agent/*` branch that adds, changes or deletes `.forgejo/workflows/**`, `.github/**`, `.yamllint`, `.ansible-lint`, `ruff.toml`, `pyproject.toml`, `.gitleaks.toml` or `.pre-commit-config.yaml` SHALL be rejected by Forgejo's protected file patterns, so a changed workflow never runs.

#### Scenario: Agent adds a workflow
- **WHEN** `agent` pushes a branch that adds `.forgejo/workflows/exfil.yml`
- **THEN** the push is rejected and no workflow run starts

### Requirement: Gate-integrity check
A required check SHALL fail any pull request from an `agent/*` branch that changes the protected gate files or the code the checks run (`tasks.py`, `.githooks/**`, `tests/**`), so such a change reaches `main` only after the owner has read it and overridden the check. Pull requests from other branches (the owner's, Renovate's) SHALL pass it, since the owner reviews and merges them anyway.

#### Scenario: Agent loosens a check in tasks.py
- **WHEN** a pull request from an `agent/*` branch changes `tasks.py`
- **THEN** the gate-integrity check fails and the pull request needs the owner's override to merge

#### Scenario: Renovate bumps a workflow pin
- **WHEN** a pull request from a `renovate/*` branch changes an action's pin in `.forgejo/workflows/`
- **THEN** the gate-integrity check passes and the pull request merges on the usual checks

### Requirement: Gate-integrity override only on otherwise green pull requests
The owner SHALL override a failing gate-integrity check only when every other required check on the pull request has passed, because Forgejo's admin merge waives all required checks on that pull request, not the gate-integrity check alone.

#### Scenario: Gate file changed and a test failing
- **WHEN** an `agent/*` pull request changes `tasks.py` and its test check fails
- **THEN** the owner does not override, and the pull request waits until the test check passes

### Requirement: Jobs holding a secret run only code from main
A job given any Actions secret SHALL run only on a push to `main`, on a schedule, or on a manual dispatch whose job condition is `github.ref == 'refs/heads/main'`, never on a pull request, a tag or another branch, because workflows run repository code (`tasks.py`, hooks, scripts) that a branch can change without touching a workflow file.

#### Scenario: Sonar on a pull request
- **WHEN** a pull request is opened
- **THEN** no job that references `SONAR_TOKEN` runs for it

#### Scenario: Manual dispatch on a branch
- **WHEN** the Sonar workflow is dispatched by hand for a branch other than `main`
- **THEN** its job is skipped and the token is not used

### Requirement: Valuable secrets stay out of this repository
This repository SHALL hold no Actions secret except `SONAR_TOKEN`, which can only upload an analysis. The Claude token, Renovate's tokens, the `pages` token, the GitHub mirror and release tokens and every write token for Artifact Keeper SHALL live in ansible-forgejo or in Forgejo's mirror settings.

#### Scenario: Listing the repository's secrets
- **WHEN** the repository's Actions secrets are listed on Forgejo
- **THEN** `SONAR_TOKEN` is the only entry

### Requirement: Merging requires the checks and the owner
`main` SHALL be protected on Forgejo so that a merge requires the lint, test, security, pull request security and gate-integrity checks to pass, and only the owner can merge. The one exception is the owner's override of a failing gate-integrity check, under the condition "Gate-integrity override only on otherwise green pull requests" states. Tags SHALL be protected so that only the owner creates them.

#### Scenario: Failing check
- **WHEN** a pull request has a failing required check and is not being overridden by the owner
- **THEN** Forgejo refuses to merge it

### Requirement: Pull requests get a Claude review
Every pull request that is not a draft SHALL get one review from the Claude review in ansible-forgejo, which reads the diff from git, runs Claude's commands sandboxed with the environment scrubbed, and posts its findings as one pull request review. The review SHALL run from ansible-forgejo's own workflow, never from a workflow on the pull request's ref.

#### Scenario: Pull request changes the review prompt
- **WHEN** a pull request edits text that looks like review instructions
- **THEN** the review still runs with ansible-forgejo's workflow and prompt, unchanged

### Requirement: Documentation is published through the mirror
A workflow in ansible-forgejo SHALL check out this repository's `main`, run `invoke docs` and commit the rendered site to the `gh-pages` branch, within 15 minutes of a change to `main` and on manual dispatch. It SHALL push as a dedicated `pages` account, the only identity allowed to write `gh-pages`. The push mirror SHALL carry the branch to GitHub, where Pages deploys from it without GitHub Actions.

#### Scenario: Merge changes a page
- **WHEN** a change to `doc/` is merged to `main`
- **THEN** within 15 minutes the `gh-pages` branch on Forgejo and on GitHub gains a commit with the rendered page, and the GitHub Pages site shows it

### Requirement: No protection rule trusts the job token
No branch or tag protection rule SHALL allow a write by Forgejo's automatic job token. A pull request job from a branch of this repository may hold that token with write access, so whatever it is allowed to write, an agent branch's code can write. The token is not an Actions secret under "Jobs holding a secret run only code from main", and a pull request job may use it, for instance to post review comments.

#### Scenario: Agent branch code pushes gh-pages
- **WHEN** code run by a pull request job from an `agent/*` branch pushes to `gh-pages` with the job's token
- **THEN** Forgejo rejects the push

## MODIFIED Requirements

### Requirement: Linting runs in three places
The same checks, the security checks of `lint-security` included, SHALL run through `invoke lint`, through the `.githooks/pre-commit` hook on staged files (enabled per clone with `invoke install-hooks`), and in `.forgejo/workflows/lint.yml` on pushes to `main` and on pull requests. A commit made on the host SHALL re-run the hook inside the Dev Container.

#### Scenario: Commit from the host
- **WHEN** a commit is made on the host with the hooks enabled
- **THEN** the hook re-executes itself in the Dev Container and lints the staged files there

#### Scenario: Staged role task with a finding
- **WHEN** a staged role task contains a Checkov or Opengrep finding
- **THEN** the hook rejects the commit, as CI would reject the pull request

### Requirement: Shell script selection
`shellcheck` SHALL check tracked `*.sh` files and tracked extension-less files whose first line is a sh/bash shebang, and SHALL NOT check `*.sh.j2` templates. The selection rule SHALL be written identically in `tasks.py`, `.githooks/pre-commit` and `.forgejo/workflows/lint.yml`.

#### Scenario: The git hook itself
- **WHEN** shell scripts are linted
- **THEN** `.githooks/pre-commit` is included and every `*.sh.j2` is skipped

### Requirement: Static analysis by SonarQube Cloud
`.forgejo/workflows/sonar.yml` SHALL scan `main` on every push with SonarQube Cloud, configured by `sonar-project.properties`, and SHALL wait for the quality gate so a rejected report or a failed gate fails the check. Coverage SHALL be excluded, since no test layer produces a report. Pull requests are not scanned by Sonar; the pull request security checks cover them.

#### Scenario: Pull request from a fork
- **WHEN** a pull request comes from a fork
- **THEN** no scan runs, as for every pull request, and the fork gets no `SONAR_TOKEN`

#### Scenario: Pull request
- **WHEN** a pull request from a branch of this repository is opened or updated
- **THEN** no Sonar scan runs and `SONAR_TOKEN` is not exposed to it

#### Scenario: Merge to main
- **WHEN** a pull request is merged to `main`
- **THEN** the scan runs on `main` and fails the check if the quality gate fails

### Requirement: Secret scanning of the whole history
`.forgejo/workflows/security.yml` SHALL run `gitleaks git --redact` over a full-depth checkout on pushes to `main`, pull requests, weekly and on demand. Exceptions SHALL live in `.gitleaks.toml` as exact values with their reasons, never as paths or disabled rules.

#### Scenario: A new fake secret
- **WHEN** a throwaway secret is added to `inventories/test/` or `group_vars/testlab/`
- **THEN** gitleaks reports it until that exact value is allowlisted in `.gitleaks.toml` with a comment

#### Scenario: A real secret is committed
- **WHEN** gitleaks finds a real secret
- **THEN** the secret is rotated, since removing it from `main` does not remove it from the scanned history
