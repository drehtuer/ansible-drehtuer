# Design: seeding the local fuzzy storage

## Context

The local rule `local` in `fuzzy_check.conf` queries `127.0.0.1:<spam.fuzzy_port>` with `mumhash`, flag `spam.fuzzy_flag`, and maps hits to `LOCAL_FUZZY_DENIED` (weight 12, `max_score = 20`). Hashes are added by the `imap` learn script on every move into `TrainSpam` with weight 10, and removed by `/fuzzydel` when a message is moved out. `rspamd-train-bulk` is the Bayes seeding tool; its lessons (account for every message, report per message, never re-send a corpus to chase a shortfall) were learned the hard way, but they rest on Bayes having a learn cache, which fuzzy does not.

## Goals / Non-Goals

**Goals:**
- Give the fuzzy storage the hashes of the spam already filed by hand.
- Make a re-run's effect predictable and documented.

**Non-Goals:**
- Seeding from ham or from the automatically filed `Spam` folder.
- Changing the live learn scripts.

## Decisions

Open — the question to settle before writing the tool:

- **Re-adding raises the weight.** With no learn cache, running the seeding twice doubles each hash's accumulated weight (capped in effect by `max_score`). Options: (a) accept it and document that a re-run strengthens every hash; (b) make the tool idempotent by checking each hash first (`rspamc fuzzy_check` / a lookup) and skipping known ones; (c) seed with a weight such that one pass already saturates `max_score`, making re-runs harmless in effect.
- **Interaction with `/fuzzydel`.** A message later moved out of `TrainSpam` deletes its hash entirely, however it was added; confirm that is acceptable for seeded hashes.

## Risks / Trade-offs

- A legitimate message misfiled in `TrainSpam` becomes a 12-point hit for every similar body → review the folder before seeding.
- Short bodies use a direct hash (`short_text_direct_hash`, `min_length = 64`), so tiny template mails could match broadly.

## Open Questions

- Which of (a), (b), (c)?
- Weight per hash: the live script's 10, or something else for a one-off seed?
