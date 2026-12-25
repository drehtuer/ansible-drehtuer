# Tasks

## 1. Lab proofs (lab Forgejo and lab runner from add-forgejo / add-forgejo-runners)

- [x] 1.1 On the lab Forgejo, create a test `agent` account with the `agent/*` protection rule and the protected file patterns from `design.md`. Add the catch-all rule from `design.md`. Push a branch that adds `.forgejo/workflows/x.yml`, one that changes `pyproject.toml`, and a new branch `x/y` outside `agent/*` that adds a workflow file. Verify: all three pushes are rejected and no workflow run starts; record in `design.md` which rule Forgejo applies when several match.
- [x] 1.2 On the lab Forgejo, check that a repository with both `.forgejo/workflows/` and `.github/workflows/` runs only the former. Verify: one test workflow in each, and only the `.forgejo` one appears in the run list. Record the result in `design.md`.
- [x] 1.3 On the lab, run the `monitoring` molecule scenario with the engine nested in a job container, unprivileged and privileged, and record both in `design.md`. Done: it works only privileged, and the owner decided for a second runner.
- [x] 1.4 On the lab Forgejo, from a pull request job on a same-repository branch, try the automatic job token: push an unprotected branch, push a branch protected to a named account, post a pull request comment, and repeat with `permissions: contents: read` and `pull-requests: write` in the workflow. Also record whether a push or a pull request made with the token starts workflow runs. Verify: record each result in `design.md`. With the catch-all rule in place, both pushes must be rejected; if either is not, stop.
- [x] 1.5 On the lab Forgejo, with `main` protected and two required checks, fail one check on a test pull request and merge it as an admin. Verify: record in `design.md` whether the admin merge waives all required checks or only the failing one, and whether Forgejo records the override.
- [x] 1.6 (with the image of 2.11 built on the lab, before it is published) On the lab, run the `monitoring` scenario as a job of the `molecule` runner. Verify: it passes, a `build` job is still unprivileged, a job in another repository naming `molecule` stays queued, and the job container of a molecule job cannot read `/dev/vda1`, write `/proc/sys/kernel/sysrq` or connect to `127.0.0.1:5432`.

## 2. Port the checks (this repository)

- [ ] 2.1 Create `.forgejo/workflows/lint.yml`, `test.yml` and `security.yml` from their `.github/workflows/` counterparts with `runs-on: build` (molecule: task 2.12), the same image digest, the same hardening and the same jobs. Verify: `invoke lint-workflows` passes once task 2.3 is done.
- [ ] 2.2 Create `.forgejo/workflows/sonar.yml` with `push` to `main` (and a `workflow_dispatch` guarded by `github.ref == 'refs/heads/main'`) as its only triggers, keeping `concurrency` with `cancel-in-progress: false`. Verify: no `pull_request` trigger in the file.
- [ ] 2.3 Point `workflow_lint_cmds()` in `tasks.py`, the workflow block of `.githooks/pre-commit` and the `actionlint` and `zizmor` steps of `.forgejo/workflows/lint.yml` at `.forgejo/workflows/*.yml`, `.github/actions` and `.pre-commit-config.yaml` explicitly, pass `actionlint` its configuration with `-config-file .github/actionlint.yaml` (it finds the file through a `.github/workflows/` directory, which task 5.2 removes), and declare `build`, `claude`, `llm-local` and `molecule` there. Verify: `invoke lint-workflows` passes, and fails on a scratch workflow with an undeclared label; `zizmor` reports a finding in a scratch file under `.forgejo/workflows/`, so it collects that directory; the commands in the three places match.
- [ ] 2.4 Write the shell-script selection rule into `.forgejo/workflows/lint.yml` identically to `tasks.py` and the hook. Verify: the three copies match, and `invoke lint-shell` passes.
- [ ] 2.5 Add the gate-integrity job to `.forgejo/workflows/lint.yml`: for a pull request whose head is `agent/*`, fail when `git diff --name-only base...head` touches a protected gate file, `tasks.py`, `.githooks/**` or `tests/**` (which holds `check_pins.py`, the SSH key scripts and the Opengrep rules); pass for any other head. Verify: on the lab, an `agent/*` pull request changing `tasks.py` fails the check, one changing only `roles/` passes, and a `renovate/*` pull request changing a workflow pin passes.
- [ ] 2.6 Add a rule to `tests/opengrep/local/` that reports a job using `secrets.*` with any trigger other than `push` to `main`, `schedule`, or `workflow_dispatch` with a `main` guard, with a test file. The automatic token (`secrets.GITHUB_TOKEN`, `secrets.FORGEJO_TOKEN`, `github.token`, `forgejo.token`) is exempt. Verify: `opengrep scan --test` passes, the rule fires on a scratch `pull_request` job that uses `SONAR_TOKEN`, and stays quiet on the pull request security job passing `github.token` to reviewdog.
- [ ] 2.7 Do not port `docs.yml`: publishing moves to ansible-forgejo (task 3.5), and the file goes with `.github/workflows/` in task 5.2. Verify: `.forgejo/workflows/` has no job that pushes with git.
- [ ] 2.8 Switch the pull request security job's reviewdog reporter to `gitea-pr-review` with the Forgejo API URL. Verify: on the lab, a pull request with a finding gets an inline comment.
- [ ] 2.9 Update `README.adoc`, `doc/` and `.claude/CLAUDE.adoc` where they name `.github/workflows/` or GitHub Actions as the CI (in `README.adoc`: the test status badge, the workflow linting paragraph, the list of where the checks run and the `docs.yml` publishing line; in `CLAUDE.adoc`: the repo layout's lint and security workflow entries and the Workflows section, whose `zizmor` paths move to `.forgejo/workflows/`), and the Purpose of `openspec/specs/tooling-and-ci/spec.md` ("checks that run on GitHub") at archive time. "Nothing here pushes with git" stays true, since publishing moves to ansible-forgejo. Verify: `invoke lint-docs` passes, and `grep -rn "github/workflows\|actions/workflows" README.adoc doc/ .claude/CLAUDE.adoc` lists only historical mentions.
- [x] 2.10 Let `roles/forgejo_runner` manage a list of runners, each with its account, subordinate ids, home, configuration directory, secret, scope, labels, `privileged`, cache, capacity and limits, and add the `molecule` runner to production and the lab with its own vaulted secret. Refuse a privileged runner without a repository scope, overlapping id ranges, and a shared account. Keep the existing runner's account, paths and registration, so nothing is registered anew. Extend `tests/static.yml` to both configurations and update `doc/FORGEJO.adoc`. Verify: on the lab the first runner keeps its UUID, a second run changes nothing, and `invoke check-drift` prints no secret.
- [ ] 2.11 In BuildContainers, add Podman and what it needs to run nested (`netavark`, `aardvark-dns`, `crun`, `nftables`, `fuse-overlayfs`) to the `ansible` image, and move the digest here. Verify: `podman --version` works in the new image, and the Dev Container still uses Docker.
- [ ] 2.12 In `.forgejo/workflows/test.yml`, run the molecule jobs with `runs-on: molecule`: start `podman system service` in the job, set `DOCKER_HOST` to its socket, and drop the "Docker access" step. No other job uses the label. Verify: every scenario passes on the lab, and `invoke lint-workflows` passes.

## 3. Forgejo configuration (ansible-forgejo)

- [ ] 3.0 Before any account or rule is created, on `carcosa` or by `self-host-renovate`, bring this change in line with `add-agent-worker` and `self-host-renovate`:
  - `agent` gets read access and works from a fork, so the `agent/*` rule, its file patterns, the gate-integrity check and task 3.1 are rewritten or dropped, here and in the spec delta. With write access it could push a `renovate/*` branch, which no rule covers and the gate-integrity check lets through;
  - decide whether the automatic job token may write to `renovate/*`. Test on the lab whether it can, and record the decision in `design.md` and the spec delta.

  Verify: `openspec validate --all --strict` passes, and neither the tasks nor the spec delta give any account but the owner, `renovate` and `pages` write access.
- [ ] 3.1 Create the bot account `agent` with write access to this repository, the `agent/*` branch rule with the protected file patterns, and the catch-all rule that lets only the owner push any branch no other rule names. Verify: as in 1.1, against `carcosa`'s Forgejo.
- [ ] 3.2 Protect `main` (owner-only merge; required checks lint, test, security, pull request security, gate-integrity) and protect tags. Verify: a pull request with a failing check cannot be merged, and `agent` cannot push a tag.
- [ ] 3.3 Set `SONAR_TOKEN` as the repository's only Actions secret, and protect `gh-pages` so only the `pages` account writes it, with no rule trusting the automatic job token. Verify: the repository's secret list shows only `SONAR_TOKEN`, and a pull request job's push to `gh-pages` is rejected.
- [ ] 3.4 Port the Claude review into ansible-forgejo: a scheduled workflow (every five minutes) that finds unreviewed head commits of open non-draft pull requests, runs the Claude Code CLI headless with the existing JSON schema, `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1` and bubblewrap on `git diff base...head`, and posts one review through Forgejo's review API with the body-only fallback. Verify: a test pull request gets exactly one review per head commit, and none for a draft.

- [ ] 3.5 Add the publishing workflow to ansible-forgejo and the `pages` bot account with its token: every ten minutes when `main`'s head differs from the commit named in the last `gh-pages` commit, and always on manual dispatch: check out `main` as `pages` (read access), fail unless the job image digest matches `.devcontainer/Dockerfile` on `main`, run `invoke docs`, replace `gh-pages` with `public/` plus `.nojekyll`, commit with `main`'s commit id and push as `pages`. Verify: a merge that changes `doc/` reaches `gh-pages` within 15 minutes, a scheduled run with nothing new makes no commit, and a manual dispatch does.

## 4. GitHub mirror (ansible-github)

- [ ] 4.1 On the mirror repository: disable Actions, issues and pull requests, remove branch protection on `main`, and set Pages to deploy from `gh-pages` `/`. Verify: the mirror's settings page shows all of it, and a mirror push starts no run.
- [ ] 4.2 Stop managing `claude-review.yml` in this repository from ansible-github (the Forgejo review replaces it). Verify: the next ansible-github run writes nothing into this repository.

## 5. Switch-over (this repository)

- [ ] 5.1 With `.forgejo/workflows/` merged, run the Forgejo checks on `main` and on a test pull request while `.github/workflows/` still exists. Verify: every required check is green on Forgejo.
- [ ] 5.2 Remove `.github/workflows/`. Verify: `invoke lint` passes in the Dev Container, `ls .github/workflows` fails, and the scratch-label check from 2.3 still fails, so `actionlint` still reads its configuration.
- [ ] 5.3 Run `invoke lint` and `invoke test-static` on the final branch. Verify: both pass.

## 6. Verification on carcosa's Forgejo

- [ ] 6.1 A pull request from a feature branch passes lint, test, security, the pull request security check and gate-integrity, and the owner merges it. Verify: Forgejo shows the checks green and the merge.
- [ ] 6.2 A push by `agent` that changes a file under `.forgejo/workflows/` is rejected. Verify: the push error names the protected file.
- [ ] 6.3 A pull request from `agent/*` gets one Claude review within ten minutes of its head commit. Verify: the review is on the pull request, posted by the ansible-forgejo workflow.
- [ ] 6.4 After a merge, Sonar reports an analysis of `main`. Verify: SonarQube Cloud shows the analysis for the merged commit, and no Sonar job ran on the pull request.
- [ ] 6.5 The GitHub mirror receives `main`, the tags and `gh-pages` and runs no Actions. The GitHub Pages site shows the change from 6.1 if it touched `doc/`. Verify: the mirror's commit list and Actions tab, and the Pages site.

## Workflow follow-up

- Archive `add-forgejo-runners` before this change: it creates the `forgejo-runner` spec whose requirements this change modifies.
- Archive `add-pr-security-checks` and `derive-ci-molecule-matrix-from-scenarios` before this change (see `design.md`, spec ordering), then `openspec archive move-ci-to-forgejo` once 6.1-6.5 hold. Both earlier changes modify requirements this change modifies again (`tooling-and-ci` and `testing` "CI runs the molecule scenarios"), and each delta carries the whole requirement. If either is still open when this one is archived, copy its requirement text again first.
- `derive-ci-molecule-matrix-from-scenarios` adds the discovery job to `.github/workflows/test.yml`; task 2.1 ports that job, not the hand-kept list.
- `self-host-renovate` goes live with or after this change; until then no Renovate pull requests reach Forgejo.
