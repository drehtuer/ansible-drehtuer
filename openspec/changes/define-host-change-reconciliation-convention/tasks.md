# Tasks

## 1. Decide

- [ ] 1.1 Choose among the options in `design.md` and record the decision there.
- [ ] 1.2 Decide whether `check-drift` gets a schedule and where it may run.

## 2. Document

- [ ] 2.1 Write the convention into `.claude/CLAUDE.adoc` (git workflow) and the runbook.
- [ ] 2.2 If the decision adds behavior (tags, a changelog task, a scheduled drift check), open a follow-up change with the spec delta.

## 3. Verify

- [ ] 3.1 Apply the convention to the next deployment and the next manual change, and confirm `invoke check-drift` shows no difference afterwards.
