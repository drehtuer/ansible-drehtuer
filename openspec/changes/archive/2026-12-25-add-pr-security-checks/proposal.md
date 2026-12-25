# Add blocking security checks on pull requests

## Why

SonarQube Cloud's pull request analysis is the only security and quality gate on a pull request beyond the linters, and it does not carry over to Forgejo: SonarQube Cloud cannot comment on Forgejo pull requests, and the free self-hosted SonarQube Community Build analyses only the main branch. After `move-ci-to-forgejo`, Sonar runs on `main` only. The checks that replace it on pull requests are command-line tools that need no server. They work on GitHub today and move to Forgejo unchanged, so this change does not depend on any Forgejo work.

The existing lint stack (ruff, shellcheck, ansible-lint, yamllint, actionlint, zizmor, gitleaks, prek) already covers most of what Sonar reports here. The gaps are:
- Python security rules;
- Ansible security rules;
- general security patterns across languages;
- dependency vulnerabilities a pull request introduces, which `dependency-review.yml` checks today but only works on GitHub;
- judging only the changed code, as Sonar's new-code gate does.

## What Changes

- **ruff**: add the `S` (flake8-bandit) and `C90` (mccabe) rule sets to `[lint] select` in `ruff.toml`, through this repository's settings in ansible-github, which writes that file. Fix the findings in the code, or suppress them inline with the reason next to the suppression.
- **Opengrep** (the LGPL fork of Semgrep CE):
  - a curated copy of the public registry rules, from the Opengrep project's copy, whose licence allows redistribution;
  - the repository's own rules, among them the Ansible security rules Checkov would have added (see `design.md`). The first one restates the "File modes are reviewed, not ignored" convention (every `0644`/`0755` `mode:` carries a marker), so the convention no longer depends on Sonar.
- **OSV-Scanner** on `uv.lock` and `package-lock.json`. It compares the scan of the base branch with the scan of the pull request and fails only on vulnerabilities the pull request introduces. A newly published advisory against an existing pin must not block unrelated pull requests; Renovate's `osvVulnerabilityAlerts` already handles those.
- **reviewdog** collects every tool's findings and keeps only those on lines the pull request adds (`-filter-mode=added`). Those fail the check and are posted as review comments: the GitHub reporter now, `gitea-pr-review` after the move.
- **The check blocks merging.** It becomes a required status check on `main`. Branch protection is configured by ansible-github now and by ansible-forgejo after the move.
- Every suppression carries its reason, the same rule as for `# shellcheck disable=`:
  - `# noqa: S…` (ruff)
  - `# nosemgrep: <id>` (Opengrep)
- The checks run in the three places the lint rule names: `invoke` (a new `lint-security` task, part of `invoke lint`), the pre-commit hook, and CI. If one tool turns out too slow for the hook, that is decided and written down here, not silently dropped.
- OSV-Scanner needs the network, so it runs in CI and as `invoke check-deps` (next to `check-pins`), not in `invoke lint` or the hook.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling-and-ci`:
  - "Enforced linting" and "Linting runs in three places" gain the new tools.
  - "Toolchain locked in the repository" covers their sources.
  - A new requirement states the changed-lines gate and the suppression rule.
  - OSV-Scanner checks the lock files, next to `dependency-review.yml` while the repository is on GitHub.

## Impact

- `ruff.toml` (through ansible-github), `tasks.py`, `.githooks/pre-commit`, `.github/workflows/lint.yml`, and the Opengrep rules under `tests/opengrep/`.
- Branch protection is managed by ansible-github: adding the required checks happens there. `dependency-review.yml` stays until the move to Forgejo.
- Opengrep, OSV-Scanner and reviewdog are not on PyPI. They come with the shared `ansible` image (BuildContainers repository), as `gitleaks` does. A Dev Container from before that image has to be recreated, or `invoke lint` and the commit hook fail.
- No host is involved. The change is verified on a pull request in this repository:
  - a pull request that adds a known finding fails with a comment on the added line;
  - the same finding in unchanged code does not fail;
  - a suppression with a reason passes.
