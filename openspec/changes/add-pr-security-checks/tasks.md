# Tasks

## 1. Tools in the build image (BuildContainers repository)

- [ ] 1.1 In the BuildContainers repository, add Opengrep, OSV-Scanner and reviewdog to the `ansible` image at pinned versions verified against their published sha256, with Renovate pins. Verify: `opengrep --version`, `osv-scanner --version` and `reviewdog -version` print the pinned versions in a container of the new image.
- [ ] 1.2 Here, let Renovate (or a manual bump) move the image digest in `.devcontainer/Dockerfile` and every workflow `container:`. Verify: after rebuilding the Dev Container, the three commands resolve inside it, and `invoke lint` is unchanged.

## 2. Python rule sets and Checkov (this repository)

- [ ] 2.1 Add `"S"` and `"C90"` to `[lint] select` in `ruff.toml`, through this repository's settings in ansible-github, fixing findings or suppressing them inline with a reason. Verify: `invoke lint-python` passes, and every `# noqa: S…` line carries a reason.
- [ ] 2.2 Add `checkov` to `pyproject.toml` and refresh `uv.lock`. Verify: `uv sync --frozen --no-build` installs it from wheels; if a dependency has no wheel, stop and ask before adding a `no-binary-package` exception.

## 3. Opengrep rules (this repository)

- [ ] 3.1 Create `tests/opengrep/registry/` with the curated copy of Semgrep registry rules and a README naming source, licence and refresh date. Verify: `opengrep scan --config tests/opengrep/registry --error .` runs offline.
- [ ] 3.2 Create `tests/opengrep/local/` with the rule for `mode: "0644"`/`"0755"` without `# NOSONAR` and the rule for suppressions without a reason, each with a test file showing it fire on a bad example and stay quiet on a good one (`opengrep scan --test`). Verify: both tests pass, and each rule fails on a deliberately broken input.

## 4. invoke and the hook (this repository)

- [ ] 4.1 Add `security_lint_cmds()` and a `lint-security` task to `tasks.py` running Checkov (`--framework ansible`, repository paths) and Opengrep (`tests/opengrep/registry`, `tests/opengrep/local`), and include it in `lint`. Verify: `invoke lint-security` passes on the cleaned repository and fails on a scratch branch with an insecure `get_url` task.
- [ ] 4.2 Clean the baseline: fix every Checkov and Opengrep finding or suppress it with a reason. Verify: `invoke lint` passes in the Dev Container.
- [ ] 4.3 Run Checkov and Opengrep on staged role, playbook and Python files in `.githooks/pre-commit`; time it on a typical commit and record the result in `design.md`. Verify: committing a staged task with a known finding is rejected, both on the host and in the Dev Container.
- [ ] 4.4 Add `check-deps` to `tasks.py`: OSV-Scanner on `uv.lock` and `package-lock.json` at the merge base and at `HEAD`, reporting only advisories new at `HEAD`. Verify: it passes on `main`, and fails on a scratch commit that pins a package to a version with a known advisory.
- [ ] 4.5 Update `doc/TESTING.adoc` or `doc/environment-setup.adoc` (wherever the lint tasks are documented) with `lint-security`, `check-deps` and the suppression syntax. Verify: `invoke lint-docs` passes.

## 5. CI (this repository, then ansible-github)

- [ ] 5.1 Add a security job to `.github/workflows/lint.yml` running `invoke lint-security` over the whole repository, in the same image and with the same hardening as the other jobs. Verify: `invoke lint-workflows` passes, and the job runs green on a pull request.
- [ ] 5.2 Add the pull request job: run ruff, Checkov and Opengrep, pipe their output through reviewdog (`-filter-mode=added`, `-fail-level=any`, GitHub pull request review reporter), and fail on what remains. When the pull request changes a security tool's pin or `tests/opengrep/`, also gate on the whole-repository result. Run `check-deps` in the same job. Verify: `invoke lint-workflows` passes.
- [ ] 5.3 In ansible-github, make the pull request job a required status check on `main` and remove the managed `dependency-review.yml` in the same run. Verify: the branch protection on GitHub lists the new check, and `dependency-review.yml` is gone from this repository's `main`.

## 6. Verification on a pull request

- [ ] 6.1 Open a test pull request that adds a Checkov finding in a role task. Verify: the check fails, a review comment sits on the added line, and merging is blocked.
- [ ] 6.2 Push to the same pull request a change that only touches a line next to an existing suppressed finding. Verify: the check passes.
- [ ] 6.3 Add `mode: "0644"` without the marker, then with it. Verify: fails, then passes.
- [ ] 6.4 Pin a package in `uv.lock` to a version with a known advisory. Verify: the dependency check fails and names it; revert and close the test pull request.
- [ ] 6.5 Run `invoke lint` and `invoke test-static` in the Dev Container on the final branch. Verify: both pass.

## Workflow follow-up

- Archive with `openspec archive add-pr-security-checks` once 6.1-6.5 hold on the real pull request.
- `move-ci-to-forgejo` switches the reviewdog reporter to `gitea-pr-review` and moves the required check to ansible-forgejo.
