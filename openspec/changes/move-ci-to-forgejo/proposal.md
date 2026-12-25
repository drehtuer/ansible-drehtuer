# Move CI from GitHub to Forgejo

## Why

Once Forgejo and its runners exist (`add-forgejo`, `add-forgejo-runners`), CI should run there:
- on our own runners;
- with secrets held on `carcosa`;
- with agents (Claude on `carcosa`, the local model on `Cthugha`) as ordinary users of the forge.

GitHub keeps the public mirror and nothing else, so its Actions are switched off there.

Agents push branches in this same repository, so any workflow on such a branch runs before anyone has looked at it, with every secret this repository holds, on any runner label it names. The design therefore keeps valuable secrets out of this repository and stops workflow changes at push time.

## What Changes

- **Workflow files move to `.forgejo/workflows/`.**
  - Forgejo reads that directory and GitHub does not, so the mirror never runs them.
  - This repository's own checks (`lint`, `test`, `security`, `sonar`, the pull request security job) stay in this repository under `.forgejo/workflows/`. Renovate has to keep moving their image digest and action pins together with `.devcontainer/Dockerfile`, which a file written from another repository would break. Agents cannot change them (see the protected files below).
  - Workflows that need valuable secrets (the Claude review, agent tasks, release publishing, documentation publishing) live in ansible-forgejo, as ansible-github writes `claude-review.yml` and `dependency-review.yml` today.
  - `.github/workflows/` is removed once the Forgejo checks have been green on `main`.
- **Jobs.** `lint`, `test`, `security` and the checks from `add-pr-security-checks` run on the `build` label in the shared `ansible` image, pinned by digest as today.
  - The molecule scenarios need a container engine. They run on a second runner on `carcosa`, with an account and the label `molecule` of its own, whose job containers are privileged inside that account's user namespace. The first runner stays unprivileged. The reasons and what it costs are in `design.md`.
  - The vault password still never reaches CI.
- **Sonar runs on `main` only** (push events) with the existing `sonar-project.properties`. `sonar.qualitygate.wait=true` is already set. The SonarQube Cloud project stays bound to the GitHub mirror, and `SONAR_TOKEN` is the only secret this repository holds, since it can do no more than upload an analysis.
- **The Claude review is ported.** `anthropics/claude-code-action`, `gh` and the code-review plugin's `gh pr diff` work only with GitHub.
  - The port runs the Claude Code CLI headless with the same JSON schema.
  - It reads the diff from git (`base...head`) and posts one pull request review through Forgejo's review API.
  - It keeps the bubblewrap sandbox and `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB`.
  - It lives in ansible-forgejo, which holds the Claude token, and runs there on a schedule that finds unreviewed pull requests, so this repository holds no token for it (`design.md`).
- **Agent identity.** A bot account `agent` may push only `agent/*` branches. It cannot merge, and it holds no secret of this repository. Agent task workflows also live in ansible-forgejo.
- **Branch protection** (configured by ansible-forgejo):
  - `main` requires the lint, test, security, pull-request security and gate-integrity checks; only the owner merges.
  - Tags are protected.
  - A catch-all rule lets only the owner push branches no other rule names, so `agent` cannot step outside `agent/*`.
  - Protected file patterns on `agent/*` cover `.forgejo/workflows/**`, `.github/**`, `.yamllint`, `.ansible-lint`, `ruff.toml`, `pyproject.toml`, `.gitleaks.toml` and `.pre-commit-config.yaml`.
  - A gate-integrity check fails any pull request from an `agent/*` branch that changes those files, `tasks.py`, `.githooks/**` or `tests/**`, as a second line behind the push rule. Pull requests from other branches (the owner's, Renovate's) pass it.
  - No protection rule trusts Forgejo's automatic job token: a pull request job from a branch of this repository may hold it with write access.
- **Rule: a job that holds a secret never runs code from a ref other than `main`.** Protecting the workflow files alone is not enough, because workflows run repository code (`tasks.py`, the hooks, scripts).
- **Linters on the new directory.** `actionlint` and `zizmor` are pointed at `.forgejo/workflows/` explicitly, since both look in `.github/workflows/` by default. The `Hardened workflows` rules (SHA pins, `persist-credentials: false`, `contents: read`) keep applying.
- **Documentation site.** `docs.yml` publishes to GitHub Pages today. Forgejo has no Pages of its own, since Codeberg's pages are a separate server. The site stays on GitHub Pages:
  - A workflow in ansible-forgejo checks out this repository's `main`, runs `invoke docs` and commits the rendered site to a `gh-pages` branch, within minutes of a change to `main` and on manual dispatch.
  - It pushes as a dedicated `pages` account, the only identity `gh-pages` accepts. A job in this repository cannot publish: its automatic token is the same for `main` and for pull request jobs, so trusting it would let an agent branch's code write the site.
  - The push mirror carries that branch to GitHub, where Pages is set to "deploy from a branch". GitHub needs no Actions for it, so they stay off on the mirror.
  - **Optional internal copy:** the same workflow also deploys the site to an nginx vhost on `carcosa` (static files, no new service), for example on the tunnel address next to Forgejo.
  - **Alternative, if the branch route fails:** GitHub builds the site itself. `docs.yml` stays in `.github/workflows/` and Actions are allowed on the mirror for that one workflow. This relies on Forgejo ignoring `.github/workflows/` once `.forgejo/workflows/` exists; verify that first.
- **On GitHub** (ansible-github): Actions, pull requests and issues are switched off on the mirror repositories, and the Renovate app is removed (`self-host-renovate`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling-and-ci`:
  - "Linting runs in three places", "Hardened workflows", "Static analysis by SonarQube Cloud" (`main` only) and "Secret scanning of the whole history" name Forgejo workflows.
  - New requirements: the agent identity, the protected files, the gate-integrity check, and the rule that jobs with secrets never run code from other refs.
- `testing`: "CI runs the molecule scenarios" names `.forgejo/workflows/test.yml`, the `molecule` runner and the engine nested in the job container. It keeps the role discovery that `derive-ci-molecule-matrix-from-scenarios` introduces, so that change is archived first. "CI order" stays as it is.
- `forgejo-runner`: the role manages several runners, so the requirements written for one now apply to each, and one of them, for molecule only, may run privileged job containers under stated limits.
- `documentation`: "Rendered with Antora" publishes from a workflow in ansible-forgejo through the `gh-pages` branch and the mirror, instead of `.github/workflows/docs.yml`.

## Impact

- **In this repository:**
  - the checks move from `.github/workflows/` to `.forgejo/workflows/`, and `.github/workflows/` is removed after the switch;
  - `tasks.py` and `.githooks/pre-commit` get the linter paths;
  - `roles/forgejo_runner` manages a list of runners, with a second vaulted secret per environment;
  - `.github/actionlint.yaml` and the specs.
- **Elsewhere:**
  - most of the work is in ansible-forgejo: the review and agent workflows, branch protection, bot accounts, secrets, the ported review;
  - the GitHub side is in ansible-github;
  - the shared `ansible` image gets Podman, in BuildContainers.
- **Verified on `carcosa`'s Forgejo:**
  - a pull request passes every required check;
  - a push by `agent` that changes a workflow file is rejected;
  - a review is posted on a pull request;
  - Sonar reports an analysis of `main`;
  - the GitHub mirror receives `main` and tags and runs no Actions;
  - the documentation site on GitHub Pages updates after a merge to `main`.
- No host maintenance window.
- **Ordering:** after `add-forgejo`, `add-forgejo-runners` and `add-pr-security-checks`. The protected-file and fork-secret behaviour must already be confirmed on the lab instance (`add-forgejo`).
