# Design

## Context

Measured on `yuggoth` with Forgejo 15.0.15, against a bare repository of another account and against a second Forgejo repository with a deploy key.

| Case | Result |
|---|---|
| Branch filter `main,gh-pages` | Only these branches are pushed, and all tags |
| No branch filter | Every branch is pushed, `renovate/*` included |
| Target has other commits on `main` | Overwritten |
| Target has a branch or tag that is not mirrored | Deleted, with and without a filter |
| A branch in the filter does not exist in Forgejo | The whole push fails, also for the others |
| Pull request refs (`refs/pull/*`) | Not pushed |
| Push to a mirrored branch | Mirrored within seconds (`sync_on_commit`) |
| Deploy key missing on the target | Nothing is pushed, `last_error` says "Permission denied (publickey)" |
| Host key differs from `known_hosts` | Nothing is pushed, `last_error` names the changed key |
| Host not in `known_hosts` | Its key is accepted unseen |

The API lists, creates and deletes mirrors, but cannot change one. It returns the address without the user.

## Decisions

**A deploy key instead of a GitHub token.**
- A deploy key reaches one repository, and it does not expire. The private half never leaves Forgejo's database, so ansible-forgejo has no secret to ask for.
- A fine-grained token would expire, would have to be typed in for each run that sets it, and needs an extra permission as soon as a commit touches `.github/workflows/`.
- The cost: a mirror created again has a new key, which has to be added on GitHub again.

**The branches are named.** `renovate/*` and unfinished branches are private, and GitHub is public. An empty list would publish all of them, so it is refused.

**A mirror that differs is reported, not replaced.** Replacing it would change the key, and the mirror would stop until someone notices. The run says what differs. Deleting it in Forgejo is a decision.

**The mirrors are described for production only.** The other settings of ansible-forgejo also apply to the lab. A lab Forgejo must never push to GitHub.

**The host key is pinned here, not in ansible-forgejo.** It is a file on the server. Only the Ed25519 key is listed. OpenSSH then asks GitHub for that type.

**Pushes after each change, and every hour.** The hourly one repeats a push that failed, for example while GitHub was down.

## Risks / Trade-offs

- [The key is added before GitHub's own commits are in Forgejo] → They disappear from `main` there. Task 3.1 compares both first. The commits stay in local clones and, for a while, in GitHub's reflog.
- [A mirror fails unnoticed, and GitHub goes stale] → Each run of ansible-forgejo prints the last push and its error. Nothing alerts on it. That needs a check of its own: comparing the public head of `main` with Forgejo's takes no secret beyond what the Pages workflow has.
- [GitHub replaces its host key] → Every push fails until `forgejo_known_hosts` is changed. That is intended.
- [Forgejo's administrator is taken over] → The mirror can publish or destroy the copy on GitHub. It reaches no other repository there.

## Rollback

Remove the deploy key on GitHub: pushes stop at once. Then delete the mirror in Forgejo and its entry in ansible-forgejo. What the first push deleted on GitHub has to be pushed again from a clone.
