# Enable the Renovate Dependency Dashboard

## Why

Renovate's Dependency Dashboard is a GitHub issue. Issues were disabled on `drehtuer/ansible-drehtuer`, so Renovate could open pull requests but not the dashboard — no overview of what is outdated or held back. Enabling them is a repository setting (Settings, General, Features), not something a commit can do. A root `renovate.json`, such as the one Renovate's onboarding pull request adds, shadows `.github/renovate.json5` and must not exist.

## What Changes

Nothing in the code. Issues are now enabled on the repository and the *Dependency Dashboard* issue is open, so the outcome is met and the change can be archived.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. Renovate's behavior is in `openspec/specs/tooling-and-ci/spec.md` (Renovate watches every pin).

## Impact

None.
