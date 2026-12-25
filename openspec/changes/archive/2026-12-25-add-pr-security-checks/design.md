# Design

## Context

See `proposal.md` for why. The current gate on a pull request is `lint.yml` (yamllint, ansible-lint, ruff, shellcheck, prek, actionlint, zizmor, OpenSpec, asciidoctor), `test.yml`, `security.yml` (gitleaks, SSH key policy), `sonar.yml` and `dependency-review.yml`. Every linter runs over the whole repository and the repository is held clean, so today a pull request fails on any finding anywhere. `tasks.py` builds each linter's command line in a `*_lint_cmds()` function, and `.githooks/pre-commit` runs the same commands on staged files. `dependency-review.yml` and `claude-review.yml` are written by ansible-github; the other workflows live here.

## Goals / Non-Goals

**Goals:**
- Close the gaps Sonar's pull request analysis covers today with tools that need no server and run the same on GitHub and Forgejo.
- Keep the repository's existing rule: the whole repository passes, findings are fixed or suppressed with a reason.
- Make the gate deterministic: the same commit gives the same result, except for the dependency check, whose advisory data changes by nature.

**Non-Goals:**
- Replacing SonarQube Cloud on `main`; it keeps running there.
- Coverage, duplication metrics or dashboards.
- Scanning the other repositories; they adopt the same tools in their own changes.

## Decisions

### Clean baseline plus an added-lines gate

The whole repository is brought to zero findings once, in this change, like every earlier linter: fixed, or suppressed inline with its reason. `invoke lint` and the push run on `main` then fail on any finding. On pull requests, reviewdog filters to added lines (`-filter-mode=added`, `-fail-level=any`) and posts review comments.

With a clean baseline and pinned rules, the two agree for ordinary pull requests. They differ when a rule set changes, which is why the whole-repository check is required as well (spec: "Updates to a security check are gated on the whole repository").

*Alternative considered:* the added-lines gate alone, with no clean baseline. Rejected: findings would accumulate in code no pull request touches, and `invoke lint` would stop meaning "clean".

*Alternative considered:* `-filter-mode=diff_context`, which also catches findings next to a change. Rejected for the gate as noisier. It stays available for comments if wanted.

### Rules live in the repository

The Opengrep run uses `--config` on rule files under `tests/opengrep/`:
- `registry/` holds a curated copy of the public rules (Python, shell, Dockerfile, Compose, GitHub Actions, nginx). It is refreshed by a commit, never at scan time.
  - It comes from `opengrep/opengrep-rules` (LGPL 2.1 with the Commons Clause), not from `semgrep/semgrep-rules`. The Semgrep Rules License there allows internal use only, and this repository is public.
  - The rules are stored as JSON, one file per folder, so that yamllint and ansible-lint do not judge them. Opengrep reads JSON only when a file is named, and skips it silently when given the folder, so `tests/lint-opengrep.sh` names each one.
  - Style rules, and rules ruff already has, are left out. Secrets stay with gitleaks.
- `local/` holds the repository's own rules: the `mode:` marker convention, plain HTTP to another host, certificate and signature checks that are switched off, and suppressions without a reason. Each has a test.

Two settings are easy to get wrong:
- Opengrep's built-in ignore list skips `tests/`. The repository's `.semgrepignore` replaces it.
- A bare `nosemgrep` also hides the finding that reports it, so that rule runs a second time with `--disable-nosem`.

*Alternative considered:* `--config auto` or `p/<ruleset>`. Rejected: fetched at scan time, so results drift between runs and the scan needs the network.

### No Checkov

Checkov was planned for the Ansible rules and tried (3.4.17, 2026-12-25). It installs from wheels alone and runs in 5 seconds, but:
- It brings about 60 packages into the toolchain, seven known vulnerabilities among them. For `orjson` (one critical) and `ecdsa` there is no fixed release, and Checkov pins a vulnerable `asteval`. It would fail this change's own dependency check.
- Of its twelve Ansible rules, four are for yum and dnf, one wants a `rescue` in every block, and one reports every `uri` call to a loopback address. The rest check certificates, plain-HTTP downloads and unsigned apt packages.

Those are rules in `tests/opengrep/local/` instead. Reconsider if Checkov drops the vulnerable packages and gains rules worth having.

### Tool sourcing

ruff is in `uv.lock` already. Opengrep, OSV-Scanner and reviewdog are single executables from their GitHub releases, and come with the shared `ansible` image, as `gitleaks` does: the image digest pins them, and the Dev Container and CI get the same ones.

*Alternative considered:* downloads in the toolchain action and in `tasks.py`, with pins checked by `invoke check-pins`. Rejected: a second place for versions, where the image already is one.

### Dependency check compares base and head

OSV-Scanner runs twice in the job: on the merge base and on the head, with `--format json`. A small script reports the advisories present only at the head. `uv.lock` and `package-lock.json` are scanned; `requirements.yml` (Galaxy) has no OSV ecosystem and stays covered by Renovate.

On Forgejo this takes the place of `dependency-review.yml`, which only works on GitHub. *Alternative considered:* OSV-Scanner's single-run mode. Rejected because it fails every pull request whenever a new advisory hits an existing pin.

### Where each check runs

| Check | `invoke` | hook | CI (`lint.yml`) |
|---|---|---|---|
| ruff `S`/`C90` | `lint-python` (already) | yes (already) | *Python* |
| Opengrep, whole repository | `lint-security` | on staged files | *Security* |
| Added-lines gate (reviewdog) | - (`tests/review-security.sh`) | - | *Security review*, pull requests |
| OSV base/head | `check-deps` | - | *Security review* |

OSV-Scanner stays out of the hook and `invoke lint` because it needs the network, as `check-pins` does. Opengrep takes about 2 seconds for the whole repository, so it stays in the hook.

*Security* runs on every pull request, so an update to Opengrep or its rules is always judged on the whole repository. There is no need to detect such a pull request.

### Required check

*Security* and *Security review* become required status checks on `main`. ansible-github configures branch protection now, and ansible-forgejo does after `move-ci-to-forgejo`. A check it lists by name is required at once, so this is applied only when both jobs are on `main`.

`dependency-review.yml` stays while the repository is on GitHub. It also sees GitHub Actions, which OSV-Scanner does not read from the lock files. It goes with the move to Forgejo, where it cannot run.

## Risks / Trade-offs

- [There is no ready-made rule set for Ansible] → ansible-lint and Sonar on `main` stay. Rules missed in practice are added to `tests/opengrep/local/`.
- [The first clean-up produces many findings at once, many of them in `tests/` and `tasks.py` (subprocess use)] → Suppress with reasons where the code is right. The reviewer reads the suppressions, not just the count.
- [reviewdog comments fail to post (token permissions, the `gitea-pr-review` reporter on Forgejo)] → Posting failures do not turn the gate green: the job's exit status comes from the filtered findings, not from the posting.
- [A curated copy of registry rules goes stale] → Refreshing it is a normal pull request, gated on the whole repository. The README in `tests/opengrep/registry/` names the date of the last refresh.
- [The build-image release is a dependency in another repository] → Do it first (tasks group 1). Until it is out, nothing in this repository calls the new executables.

## Migration Plan

1. Release the build image with the three executables (done). Renovate moves the digest here (done).
2. Clean the baseline and add `lint-security`, the hook lines, `check-deps` and the two CI jobs, in one pull request.
3. In ansible-github, after that is merged: select the ruff rule sets and make the two jobs required.

Rollback: drop the required checks in ansible-github; the old gate still works.
