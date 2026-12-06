## Context

The repository is the source of truth for one production host. Changes reach the host only when someone runs `invoke run-playbook` after merging; `roles/deploy_stamp` records on the host which component was deployed from which commit. `invoke check-drift` (`--check --diff`, local only, needs the vault password) reports differences between the repository and the host. OpenSpec now holds behavior as specs and open work as changes, and archives each change with its date once verified.

## Goals / Non-Goals

**Goals:**
- One place that answers "what changed on the host, and when".
- A defined path for an emergency manual change back into the repository.

**Non-Goals:**
- Release versioning of the repository as a product; it documents one host as it is now.

## Decisions

Open. Options:

1. **Git plus deploy stamps, no changelog file.** The stamp on the host names the deployed commit per component; `git log` explains it; archived OpenSpec changes list behavior changes. Cheapest, nothing to keep in step. Weakness: no single human-readable timeline.
2. **Archived OpenSpec changes as the changelog.** Every behavior change is a change archived with its date once verified on the host, so `openspec/changes/archive/` is already a dated log of what reached production. Needs the discipline that hot fixes also go through a change.
3. **A `CHANGELOG.adoc` or date tags on `main`.** Explicit, but a second record to keep in step with git and OpenSpec.

For reconciliation, in every option: a manual change on the host is followed within a working day by a branch that writes it into the role (or a decision to revert it), and is closed when `invoke check-drift --playbook=<playbook>` shows no difference.

## Risks / Trade-offs

- Any convention that depends on discipline fails silently. A scheduled `check-drift` would surface unreconciled changes, but it needs the vault password and so cannot run in CI.

## Open Questions

- Should `check-drift` run on a schedule somewhere that holds the vault password, and where would its report go?
