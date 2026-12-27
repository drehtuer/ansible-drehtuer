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

### Requirement: Agents work from a fork
The Forgejo bot account `agent` SHALL have read access only, and SHALL propose changes as pull requests from its own fork. No account but the owner, `renovate` and `pages` SHALL have write access to this repository.

#### Scenario: Agent pushes to the repository
- **WHEN** `agent` pushes a commit to any branch or tag of this repository
- **THEN** Forgejo rejects the push

#### Scenario: Another account with write access
- **WHEN** ansible-forgejo runs and finds an account with write access that it does not list
- **THEN** the run fails and names the account

### Requirement: Code from a fork runs only after approval
A workflow run for a pull request from a fork SHALL start only after the owner has approved it, and every later push SHALL need a new approval. The owner SHALL approve with "Approve once", never with "Approve always".

#### Scenario: Agent changes a workflow
- **WHEN** `agent` opens a pull request from its fork that adds `.forgejo/workflows/exfil.yml`
- **THEN** no run starts before the owner approves it, and an approved run gets no secret and cannot push

#### Scenario: Push after the approval
- **WHEN** `agent` pushes again after the owner chose "Approve once"
- **THEN** the new run waits for approval again

### Requirement: This repository holds no secret
This repository SHALL hold no Actions secret, and no workflow in it SHALL use one, because code in a pull request job can start a workflow of its own with the automatic job token. The automatic job token is not a secret in this sense.

#### Scenario: Listing the repository's secrets
- **WHEN** the repository's Actions secrets are listed on Forgejo
- **THEN** the list is empty

#### Scenario: A workflow names a secret
- **WHEN** a workflow in `.forgejo/workflows/` uses `secrets.SONAR_TOKEN`
- **THEN** `invoke lint-security` fails

#### Scenario: Job starts its own workflow
- **WHEN** code in a pull request job pushes a workflow to `renovate/x` and dispatches it
- **THEN** that run finds no secret

### Requirement: Secrets live in ansible-forgejo
The Claude token, `SONAR_TOKEN`, Renovate's tokens, the `pages` token, the GitHub mirror and release tokens and every write token for Artifact Keeper SHALL live in ansible-forgejo or in Forgejo's mirror settings.

#### Scenario: Sonar scan
- **WHEN** `main` is scanned
- **THEN** the job runs in ansible-forgejo, and no job of this repository sees `SONAR_TOKEN`

### Requirement: Merging requires the checks and the owner
`main` SHALL be protected on Forgejo so that a merge requires the lint, test, security and pull request security checks to pass, and only the owner can push or merge. The owner SHALL override a failing check only when every other required check has passed, because Forgejo's admin merge waives all of them. Tags SHALL be protected so that only the owner creates them.

#### Scenario: Failing check
- **WHEN** a pull request has a failing required check and is not being overridden by the owner
- **THEN** Forgejo refuses to merge it

### Requirement: Pull requests get a Claude review
Every pull request that is not a draft SHALL get one review from the Claude review in ansible-forgejo, which reads the diff from git, runs Claude's commands sandboxed with the environment scrubbed, and posts its findings as one pull request review. The review SHALL run from ansible-forgejo's own workflow, never from a workflow on the pull request's ref.

The review SHALL begin with the gate files the pull request changes: the workflows, the code the checks run and the linters' configuration.

#### Scenario: Agent loosens a check in tasks.py
- **WHEN** a pull request from a fork changes `tasks.py`
- **THEN** the review names the file at the top, whether or not the owner has approved a workflow run

#### Scenario: Pull request changes the review prompt
- **WHEN** a pull request edits text that looks like review instructions
- **THEN** the review still runs with ansible-forgejo's workflow and prompt, unchanged

### Requirement: Documentation is published through the mirror
A workflow in ansible-forgejo SHALL check out this repository's `main`, run `invoke docs` and commit the rendered site to the `gh-pages` branch, within 15 minutes of a change to `main` and on manual dispatch. It SHALL push as a dedicated `pages` account, the only identity allowed to write `gh-pages`. The push mirror SHALL carry the branch to GitHub, where Pages deploys from it without GitHub Actions.

#### Scenario: Merge changes a page
- **WHEN** a change to `doc/` is merged to `main`
- **THEN** within 15 minutes the `gh-pages` branch on Forgejo and on GitHub gains a commit with the rendered page, and the GitHub Pages site shows it

### Requirement: No protection rule trusts the job token
No branch or tag protection rule SHALL allow a write by Forgejo's automatic job token. A job on a branch of this repository holds that token with write access, and it can write to `renovate/*`, which has no rule. Every other branch and every tag SHALL be covered by a rule.

#### Scenario: Pull request code pushes gh-pages
- **WHEN** code run by a pull request job from a branch of this repository pushes to `gh-pages` with the job's token
- **THEN** Forgejo rejects the push

#### Scenario: Pull request code creates a branch
- **WHEN** the same code pushes a new branch `fix/x`
- **THEN** Forgejo rejects the push

### Requirement: Runner jobs install the collections from the cache
On a Forgejo runner with a package cache, a job SHALL install the collections of `requirements.yml` from Artifact Keeper's copy of the pinned release tags, so that it needs neither GitHub nor Galaxy for a version the cache has. `requirements.yml` SHALL stay the only list of versions. Without a package cache (GitHub's CI, the Dev Container, a rebuild of the host) it SHALL be installed as it is, from GitHub.

#### Scenario: GitHub and Galaxy are down
- **WHEN** a job on a runner installs the collections, the cache has the pinned versions, and neither the job nor Artifact Keeper reaches GitHub or Galaxy
- **THEN** every collection is installed

#### Scenario: Renovate moves a collection
- **WHEN** a pull request pins a version the cache does not have
- **THEN** its first job makes Artifact Keeper fetch and keep that version, with nothing to publish by hand

#### Scenario: Version cannot be fetched
- **WHEN** the cache does not have a pinned version and GitHub does not answer
- **THEN** the job fails and names the archive it could not get

#### Scenario: Job on GitHub
- **WHEN** the same commit is tested on GitHub
- **THEN** the collections are cloned from GitHub, and the cache is not asked

## MODIFIED Requirements

### Requirement: Linting runs in three places
The same checks, the security checks of `lint-security` included, SHALL run through `invoke lint`, through the `.githooks/pre-commit` hook on staged files (enabled per clone with `invoke install-hooks`), and in `.forgejo/workflows/lint.yml` on pushes to `main` and on pull requests. A commit made on the host SHALL re-run the hook inside the Dev Container.

#### Scenario: Commit from the host
- **WHEN** a commit is made on the host with the hooks enabled
- **THEN** the hook re-executes itself in the Dev Container and lints the staged files there

#### Scenario: Staged role task with a finding
- **WHEN** a staged role task contains an Opengrep finding
- **THEN** the hook rejects the commit, as CI would reject the pull request

### Requirement: Shell script selection
`shellcheck` SHALL check tracked `*.sh` files and tracked extension-less files whose first line is a sh/bash shebang, and SHALL NOT check `*.sh.j2` templates. The selection rule SHALL be written identically in `tasks.py`, `.githooks/pre-commit` and `.forgejo/workflows/lint.yml`.

#### Scenario: The git hook itself
- **WHEN** shell scripts are linted
- **THEN** `.githooks/pre-commit` is included and every `*.sh.j2` is skipped

### Requirement: Static analysis by SonarQube Cloud
A workflow in ansible-forgejo SHALL scan this repository's `main` with SonarQube Cloud within 15 minutes of a change, configured by `sonar-project.properties`, and SHALL wait for the quality gate so a rejected report or a failed gate fails the run. Coverage SHALL be excluded, since no test layer produces a report. Pull requests are not scanned by Sonar; the pull request security checks cover them.

#### Scenario: Pull request from a fork
- **WHEN** a pull request comes from a fork
- **THEN** no scan runs, as for every pull request, and the fork gets no `SONAR_TOKEN`

#### Scenario: Pull request
- **WHEN** a pull request from a branch of this repository is opened or updated
- **THEN** no Sonar scan runs and `SONAR_TOKEN` is not exposed to it

#### Scenario: Merge to main
- **WHEN** a pull request is merged to `main`
- **THEN** the scan runs on `main` and fails if the quality gate fails

### Requirement: Secret scanning of the whole history
`.forgejo/workflows/security.yml` SHALL run `gitleaks git --redact` over a full-depth checkout on pushes to `main`, pull requests, weekly and on demand. Exceptions SHALL live in `.gitleaks.toml` as exact values with their reasons, never as paths or disabled rules.

#### Scenario: A new fake secret
- **WHEN** a throwaway secret is added to `inventories/test/` or `group_vars/testlab/`
- **THEN** gitleaks reports it until that exact value is allowlisted in `.gitleaks.toml` with a comment

#### Scenario: A real secret is committed
- **WHEN** gitleaks finds a real secret
- **THEN** the secret is rotated, since removing it from `main` does not remove it from the scanned history
