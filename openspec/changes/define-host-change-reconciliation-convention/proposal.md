# Define a changelog and reconciliation convention

## Why

There is no changelog or versioning convention for the infrastructure itself. Two things go unrecorded: what was deployed to `carcosa` and when (git says what was merged, not what was run), and how an emergency manual change on the host gets back into the repository. `invoke check-drift` can show that the host differs, but nothing says what to do with a difference once found.

## What Changes

Decide and document a convention, then apply it:

- How a deployment is recorded. `roles/deploy_stamp` already records per component what was deployed, after the role succeeded; decide whether that plus git history is the record, or whether merges to `main` also get a changelog entry or a tag.
- How a manual change on the host is reconciled: write it back into the role (or revert it on the host) in a change of its own, confirmed by `invoke check-drift` showing no difference for that playbook.
- Whether OpenSpec archive entries (`openspec/changes/archive/`) serve as the changelog of behavior changes, since every verified change is archived with a date.

## Capabilities

### New Capabilities

None until decided. If the convention adds behavior (for example a scheduled drift check or tags), a follow-up change adds the requirement to `testing` or `tooling-and-ci`.

### Modified Capabilities

None.

## Impact

- Documentation: `.claude/CLAUDE.adoc` (git workflow) and the runbook (`openspec/changes/write-day-2-runbook/`).
- Possibly `roles/deploy_stamp`, `tasks.py` (a tag or changelog task) and the workflows.
