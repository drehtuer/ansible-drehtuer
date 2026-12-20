# Tasks

## 1. Lab proofs (lab Forgejo and lab runner from add-forgejo / add-forgejo-runners)

- [ ] 1.1 On the lab Forgejo, create a test `agent` account with the `agent/*` protection rule and the protected file patterns from `design.md`. Push a branch that adds `.forgejo/workflows/x.yml` and one that changes `pyproject.toml`. Verify: both pushes are rejected and no workflow run starts.
- [ ] 1.2 On the lab Forgejo, check that a repository with both `.forgejo/workflows/` and `.github/workflows/` runs only the former. Verify: one test workflow in each, and only the `.forgejo` one appears in the run list. Record the result in `design.md`.
- [ ] 1.3 On the lab runner, run the `monitoring` molecule scenario in an unprivileged `build` job, against a Podman service started inside the job container (`DOCKER_HOST` pointing at that nested socket, no host socket mounted). Verify: the scenario passes, idempotence included, and the job container is still unprivileged with no engine socket from the host. If it does not work without a host socket or a privileged container, stop and take the decision described in `design.md` to the owner; do not relax the runner spec here.
- [ ] 1.4 On the lab Forgejo, check whether a `main`-only job can push a `gh-pages` branch with the automatic job token. Verify: a commit appears on `gh-pages`; otherwise switch to the ansible-forgejo fallback in `design.md`.
- [ ] 1.5 On the lab Forgejo, with `main` protected and two required checks, fail one check on a test pull request and merge it as an admin. Verify: record in `design.md` whether the admin merge waives all required checks or only the failing one, and whether Forgejo records the override.

## 2. Port the checks (this repository)

- [ ] 2.1 Create `.forgejo/workflows/lint.yml`, `test.yml` and `security.yml` from their `.github/workflows/` counterparts with `runs-on: build`, the same image digest, the same hardening and the same jobs. Verify: `invoke lint-workflows` passes once task 2.3 is done.
- [ ] 2.2 Create `.forgejo/workflows/sonar.yml` with `push` to `main` (and a `workflow_dispatch` guarded by `github.ref == 'refs/heads/main'`) as its only triggers, keeping `concurrency` with `cancel-in-progress: false`. Verify: no `pull_request` trigger in the file.
- [ ] 2.3 Point `workflow_lint_cmds()` in `tasks.py` and the workflow block of `.githooks/pre-commit` at `.forgejo/workflows/*.yml`, `.github/actions` and `.pre-commit-config.yaml` explicitly, and declare `build`, `claude` and `llm-local` in `.github/actionlint.yaml`. Verify: `invoke lint-workflows` passes, and fails on a scratch workflow with an undeclared label.
- [ ] 2.4 Write the shell-script selection rule into `.forgejo/workflows/lint.yml` identically to `tasks.py` and the hook. Verify: the three copies match, and `invoke lint-shell` passes.
- [ ] 2.5 Add the gate-integrity job to `.forgejo/workflows/lint.yml`: for a pull request whose head is `agent/*`, fail when `git diff --name-only base...head` touches a protected gate file, `tasks.py`, `.githooks/**` or `tests/opengrep/**`; pass for any other head. Verify: on the lab, an `agent/*` pull request changing `tasks.py` fails the check, one changing only `roles/` passes, and a `renovate/*` pull request changing a workflow pin passes.
- [ ] 2.6 Add a rule to `tests/opengrep/local/` that reports a job using `secrets.*` with any trigger other than `push` to `main`, `schedule`, or `workflow_dispatch` with a `main` guard, with a test file. Verify: `opengrep scan --test` passes, and the rule fires on a scratch `pull_request` job that uses `SONAR_TOKEN`.
- [ ] 2.7 Port `docs.yml` to `.forgejo/workflows/docs.yml`: on `push` to `main` and on a `workflow_dispatch` guarded by `github.ref == 'refs/heads/main'`, run `invoke docs`, then replace the `gh-pages` branch content with `public/` plus `.nojekyll` and push. Verify: `invoke lint-workflows` passes.
- [ ] 2.8 Switch the pull request security job's reviewdog reporter to `gitea-pr-review` with the Forgejo API URL. Verify: on the lab, a pull request with a finding gets an inline comment.
- [ ] 2.9 Update `doc/` where it names `.github/workflows/` or GitHub Actions as the CI, and the Purpose of `openspec/specs/tooling-and-ci/spec.md` ("checks that run on GitHub") at archive time. Verify: `invoke lint-docs` passes, and `grep -rn "github/workflows" doc/` lists only historical mentions.

## 3. Forgejo configuration (ansible-forgejo)

- [ ] 3.1 Create the bot account `agent` with write access to this repository, and the `agent/*` branch rule with the protected file patterns. Verify: as in 1.1, against `carcosa`'s Forgejo.
- [ ] 3.2 Protect `main` (owner-only merge; required checks lint, test, security, pull request security, gate-integrity) and protect tags. Verify: a pull request with a failing check cannot be merged, and `agent` cannot push a tag.
- [ ] 3.3 Set `SONAR_TOKEN` as the repository's only Actions secret, and protect `gh-pages` so only the Actions job writes it. Verify: the repository's secret list shows only `SONAR_TOKEN`.
- [ ] 3.4 Port the Claude review into ansible-forgejo: a scheduled workflow (every five minutes) that finds unreviewed head commits of open non-draft pull requests, runs the Claude Code CLI headless with the existing JSON schema, `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1` and bubblewrap on `git diff base...head`, and posts one review through Forgejo's review API with the body-only fallback. Verify: a test pull request gets exactly one review per head commit, and none for a draft.

## 4. GitHub mirror (ansible-github)

- [ ] 4.1 On the mirror repository: disable Actions, issues and pull requests, remove branch protection on `main`, and set Pages to deploy from `gh-pages` `/`. Verify: the mirror's settings page shows all of it, and a mirror push starts no run.
- [ ] 4.2 Stop managing `claude-review.yml` in this repository from ansible-github (the Forgejo review replaces it). Verify: the next ansible-github run writes nothing into this repository.

## 5. Switch-over (this repository)

- [ ] 5.1 With `.forgejo/workflows/` merged, run the Forgejo checks on `main` and on a test pull request while `.github/workflows/` still exists. Verify: every required check is green on Forgejo.
- [ ] 5.2 Remove `.github/workflows/`. Verify: `invoke lint` passes in the Dev Container, and `ls .github/workflows` fails.
- [ ] 5.3 Run `invoke lint` and `invoke test-static` on the final branch. Verify: both pass.

## 6. Verification on carcosa's Forgejo

- [ ] 6.1 A pull request from a feature branch passes lint, test, security, the pull request security check and gate-integrity, and the owner merges it. Verify: Forgejo shows the checks green and the merge.
- [ ] 6.2 A push by `agent` that changes a file under `.forgejo/workflows/` is rejected. Verify: the push error names the protected file.
- [ ] 6.3 A pull request from `agent/*` gets one Claude review within ten minutes of its head commit. Verify: the review is on the pull request, posted by the ansible-forgejo workflow.
- [ ] 6.4 After a merge, Sonar reports an analysis of `main`. Verify: SonarQube Cloud shows the analysis for the merged commit, and no Sonar job ran on the pull request.
- [ ] 6.5 The GitHub mirror receives `main`, the tags and `gh-pages` and runs no Actions. The GitHub Pages site shows the change from 6.1 if it touched `doc/`. Verify: the mirror's commit list and Actions tab, and the Pages site.

## Workflow follow-up

- Archive `add-pr-security-checks` and `derive-ci-molecule-matrix-from-scenarios` before this change (see `design.md`, spec ordering), then `openspec archive move-ci-to-forgejo` once 6.1-6.5 hold. Both earlier changes modify requirements this change modifies again (`tooling-and-ci` and `testing` "CI runs the molecule scenarios"), and each delta carries the whole requirement. If either is still open when this one is archived, copy its requirement text again first.
- `derive-ci-molecule-matrix-from-scenarios` adds the discovery job to `.github/workflows/test.yml`; task 2.1 ports that job, not the hand-kept list.
- `self-host-renovate` goes live with or after this change; until then no Renovate pull requests reach Forgejo.
