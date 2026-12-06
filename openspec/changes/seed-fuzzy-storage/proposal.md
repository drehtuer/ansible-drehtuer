# Seed the local fuzzy storage from TrainSpam

## Why

`roles/spam` runs RSpamd's `worker "fuzzy"` and `roles/imap`'s learn scripts post a body hash (`/fuzzyadd?flag=<spam.fuzzy_flag>&weight=10`) for every message moved into `TrainSpam`. That signal only grows from the day it was deployed, so it does nothing for the campaign that motivated it until the same bodies come round again. A corpus already exists: the messages sitting in `TrainSpam` on `carcosa`. Seeding the storage from it is the fuzzy counterpart of what `rspamd-train-bulk` does for Bayes.

## What Changes

- Decide first (see design.md): fuzzy storage has no learn cache, so re-adding a hash *raises its weight* rather than being refused. A re-run is a stronger claim, not a duplicated one. Settle whether that is a problem or the point before writing anything.
- Then add a seeding tool to `roles/spam` (deployed, never run by the role), modelled on `rspamd-train-bulk`'s per-message accounting and report but not a copy of it, that runs the equivalent of `rspamc fuzzy_add -f <spam.fuzzy_flag> -w 10` over a Maildir folder.
- Run it once on `carcosa` over the `TrainSpam` corpus.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None yet. Once the re-run question is decided, add a `spam` requirement for the tool's behavior (as for the bulk Bayes tool) in this change.

## Impact

- `roles/spam` (new script template and deploy task), tests for it.
- Redis: the fuzzy hashes live in the shared instance beside the Bayes tokens.
- The flag must be `spam.fuzzy_flag` (11) and the weight should match the learn script's `10`, or the seeded hashes and the live ones disagree.
