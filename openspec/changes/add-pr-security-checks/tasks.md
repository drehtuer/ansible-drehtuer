# Tasks

## 1. Tools in the build image (BuildContainers repository)

- [x] 1.1 Add Opengrep, OSV-Scanner and reviewdog to the `ansible` image at pinned versions verified against their published sha256, with Renovate pins (drehtuer/BuildContainers#32). Verified: 2.2.0, 2.8.1 and 0.21.3 answer in a container of the new image.
- [x] 1.2 Move the image digest in `.devcontainer/Dockerfile` and every workflow `container:` (drehtuer/ansible-drehtuer#350). Verified: the three commands resolve in a Dev Container built from it. One created before has to be recreated.

## 2. Python rule sets

- [ ] 2.1 (set in drehtuer/ansible-github#83; its pull request here, drehtuer/ansible-drehtuer#352, is still to be merged) Add `"S"` and `"C90"` to `[lint] select` in `ruff.toml`, through this repository's settings in ansible-github. Verify: `invoke lint-python` passes, and every `# noqa: S…` line carries a reason.
- [x] 2.2 Decide on Checkov. Left out, see `design.md`.

## 3. Opengrep rules (this repository)

- [x] 3.1 Create `tests/opengrep/registry/` with the curated copy of public rules and a README naming source, licence and refresh date. Verified: the scan passes in a container without a network.
- [x] 3.2 Create `tests/opengrep/local/` with the rules `design.md` names, each with a test. Verified: `opengrep test` passes, and a role written to break all five rules is reported by each.

## 4. invoke and the hook (this repository)

- [x] 4.1 Add a `lint-security` task to `tasks.py` and include it in `lint`. Verified: it passes on the repository and fails on a role with an insecure `get_url` task.
- [x] 4.2 Clean the baseline: fix every finding or suppress it with a reason.
- [x] 4.3 Run Opengrep on staged files in `.githooks/pre-commit`. Verified by running the hook in a container of the new image: it rejects a staged task with a finding, and passes clean files.
- [x] 4.4 Add `check-deps`: OSV-Scanner on `uv.lock` and `package-lock.json` at the merge base and now, reporting only what is new. Verified: it passes on this branch, and fails when Jinja2 is pinned to 2.11.0.
- [x] 4.5 Document `lint-security`, `check-deps` and the suppression syntax in `doc/TESTING.adoc`.

## 5. CI (this repository, then ansible-github)

- [x] 5.1 Add the *Security* job to `.github/workflows/lint.yml`: the rule tests and Opengrep over the whole repository. Verified: `invoke lint-workflows` passes, and the job is green on drehtuer/ansible-drehtuer#350.
- [x] 5.2 Add the *Security review* job: `tests/review-security.sh` with reviewdog commenting on the pull request, then `check-deps`. Verified: `invoke lint-workflows` passes, and the job is green on drehtuer/ansible-drehtuer#350, which has no findings.
- [x] 5.3 In ansible-github, make both jobs required status checks on `main`, once they are on `main` (drehtuer/ansible-github#83). Verified: the active ruleset `main` on GitHub requires *Security*, *Security review* and `dependency-review`.

## 6. Verification on a pull request

- [x] 6.1 Open a test pull request that adds an Opengrep finding in a role task. Verified on drehtuer/ansible-drehtuer#353: the check fails, a review comment sits on the added line, and merging is blocked by *Security* and *Security review* alone.
- [x] 6.2 Push to the same pull request a change that only touches a line next to an existing suppressed finding. Verified: the check passes.
- [x] 6.3 Add `mode: "0644"` without the marker, then with it. Verified: fails, then passes.
- [x] 6.4 Pin a package in `uv.lock` to a version with a known advisory. Verified on drehtuer/ansible-drehtuer#353: the dependency check fails and names the four advisories of Jinja2 3.1.3.
- [x] 6.5 Run `invoke lint` and `invoke test-static` in the Dev Container on the final branch. Verified: both pass, and so does ruff with the `S` and `C90` rule sets.

## Workflow follow-up

- Archive with `openspec archive add-pr-security-checks` once 6.1-6.5 hold on the real pull request.
- `move-ci-to-forgejo` switches the reviewdog reporter to `gitea-pr-review` and moves the required check to ansible-forgejo.
