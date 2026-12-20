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

With a clean baseline and pinned rules, the two agree for ordinary pull requests. They differ when a rule set changes, which is why a pull request that moves a tool's pin or its rule files also runs the whole-repository check and is gated on it (spec: "Updates to a security check are gated on the whole repository").

*Alternative considered:* the added-lines gate alone, with no clean baseline. Rejected: findings would accumulate in code no pull request touches, and `invoke lint` would stop meaning "clean".

*Alternative considered:* `-filter-mode=diff_context`, which also catches findings next to a change. Rejected for the gate as noisier. It stays available for comments if wanted.

### Rules live in the repository

The Opengrep run uses `--config` on rule files under `tests/opengrep/`:
- `registry/` holds a curated copy of Semgrep registry rules (Python, Bash, YAML, Dockerfile, generic secrets). It is refreshed by a commit, never at scan time. Its licence allows internal use, so a copy in this repository is fine; the README there names the source and the refresh date.
- `local/` holds the repository's own rules: the `mode:` marker convention, and bare suppressions without a reason.

*Alternative considered:* `--config auto` or `p/<ruleset>`. Rejected: fetched at scan time, so results drift between runs and the scan needs the network.

### Tool sourcing

| Tool | Source | Pinned by |
|---|---|---|
| ruff (rule sets `S`, `C90`) | PyPI, already in `uv.lock` | `uv.lock` |
| Checkov | PyPI, added to `pyproject.toml` | `uv.lock` |
| Opengrep, OSV-Scanner, reviewdog | single executables from their GitHub releases | see below |

For the three executables there are two options:
- **(a) The shared `ansible` image** in the BuildContainers repository, as `gitleaks` is today. The image digest pins them, and the Dev Container and CI get them together.
- **(b) Downloads in the toolchain action and in a `tasks.py` helper,** with `# renovate:` pins and sha256 values checked by `invoke check-pins`.

**Decision: (a).** It matches the "Restricted container user" rule (tools come from the image, a thin layer or a lock file) and puts the version in one place. The cost is a release of the build image before this change can land. (b) remains the fallback if the image cannot carry them (for example an architecture without a release binary).

Checkov must install wheels-only under `uv sync --frozen --no-build`. If one of its dependencies has no wheel, that dependency becomes a second `no-binary-package` exception, which `CLAUDE.adoc` requires asking about first.

### Dependency check compares base and head

OSV-Scanner runs twice in the job: on the merge base and on the head, with `--format json`. A small script reports the advisories present only at the head. `uv.lock` and `package-lock.json` are scanned; `requirements.yml` (Galaxy) has no OSV ecosystem and stays covered by Renovate.

This replaces `dependency-review.yml`, which only works on GitHub. *Alternative considered:* OSV-Scanner's single-run mode. Rejected because it fails every pull request whenever a new advisory hits an existing pin.

### Where each check runs

| Check | `invoke` | hook | CI |
|---|---|---|---|
| ruff `S`/`C90` | `lint-python` (already) | yes (already) | `lint.yml` |
| Checkov, Opengrep | `lint-security` | on staged files | `lint.yml`, whole repository |
| Added-lines gate (reviewdog) | - | - | pull request job |
| OSV base/head | `check-deps` | - | pull request job |

OSV-Scanner stays out of the hook and `invoke lint` because it needs the network, as `check-pins` does. If Checkov proves too slow for the hook on a typical commit, measure it and record the decision here; the spec does not change for that.

### Required check

The added-lines job becomes a required status check on `main`. ansible-github configures branch protection now, and ansible-forgejo does after `move-ci-to-forgejo`. `dependency-review.yml` is removed by ansible-github in the same step that adds the new check, so there is never a window without a dependency gate.

## Risks / Trade-offs

- [Checkov's Ansible coverage is thinner than for Terraform] → It is one layer among ansible-lint, Opengrep's own rules and Sonar on `main`. Rules missed in practice are added to `tests/opengrep/local/`.
- [The first clean-up produces many findings at once, many of them in `tests/` and `tasks.py` (subprocess use)] → Suppress with reasons where the code is right. The reviewer reads the suppressions, not just the count.
- [reviewdog comments fail to post (token permissions, the `gitea-pr-review` reporter on Forgejo)] → Posting failures do not turn the gate green: the job's exit status comes from the filtered findings, not from the posting.
- [A curated copy of registry rules goes stale] → Refreshing it is a normal pull request, gated on the whole repository. The README in `tests/opengrep/registry/` names the date of the last refresh.
- [The build-image release is a dependency in another repository] → Do it first (tasks group 1). Until it is out, nothing in this repository calls the new executables.

## Migration Plan

1. Release the build image with the three executables. Renovate moves the digest here.
2. Add Checkov to `uv.lock` and the ruff rule sets, then clean the baseline in the same pull request, with `invoke lint` green.
3. Add `lint-security`, the hook lines, `check-deps` and the pull request job. Make the new check required and remove `dependency-review.yml` (ansible-github).

Rollback: drop the required check in ansible-github; the old gate (`lint.yml` without the security part) still works.

## Open Questions

- Which Semgrep registry rule packs go into the curated copy. Start from the Python, Bash and secrets packs and trim by what fires on this repository; that does not change the spec.
