# Confirm shellcheck and the security workflow in CI

## Why

`shellcheck` in `lint.yml` and the two jobs of `.github/workflows/security.yml` (*Secrets in history*, *SSH public keys*) were first run locally, at the versions CI pins, before they were committed. What remained was seeing the same result on the CI runners: a gitleaks finding there is either a fake value to add to `.gitleaks.toml` with a reason, or a real secret to rotate — and removing a secret from `main` does not remove it from the history the job scans.

## What Changes

Nothing in the code; this is a watch item. On `main`, the *Lint* workflow (including the *Shell* job) and the *Security* workflow are green on push, and the *Security* workflow is green on its weekly schedule. The outcome is therefore met and the change can be archived.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. The behavior is already in `openspec/specs/tooling-and-ci/spec.md` (Enforced linting, Secret scanning of the whole history, SSH public key policy).

## Impact

None.
