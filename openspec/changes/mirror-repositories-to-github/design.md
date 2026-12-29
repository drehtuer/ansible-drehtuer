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

**Pages is switched after the first push.** Its source can only be a branch that exists on GitHub, and `gh-pages` gets there with the first push. Until then the site stays as the last run of `docs.yml` left it.

**`.github/workflows/` goes before the first push.** Then the mirror has no workflow to run, even if Actions are ever enabled there again.

**ansible-github writes no file into a mirrored repository.** Today it opens a pull request for each file it manages, because the ruleset of `main` asks for one. Without the ruleset it commits to `main` directly, and the next push of the mirror removes that commit. So the entry of this repository there has to leave out every managed file: the workflows, the linter settings and the skills. They are updated here by hand from then on, as in ansible-forgejo.

**Pages works without Actions.** GitHub's documentation says that a site "will always be deployed with a GitHub Actions workflow run". Tested on 2026-12-29 with a throwaway repository whose Actions were disabled, and with a deploy key for every push:

| Case | Result |
|---|---|
| Push to `gh-pages`, Pages set to that branch | On the site after 5 to 10 seconds, no Actions run |
| Folder starting with `_`, with `.nojekyll` | Served |
| Push to `gh-pages` while Pages is still set to "GitHub Actions" | The site stays as it is |
| Pages changed from "GitHub Actions" to `gh-pages` | GitHub allows the branch in the environment `github-pages` by itself, but publishes nothing |
| Then a build requested (`POST /repos/{owner}/{repo}/pages/builds`), or the next push to `gh-pages` | Published |

So Actions are disabled on the mirror, and task 4.7 requests one build.

**Claude Code opens pull requests with `git push`.** Once GitHub is a mirror, every change starts in Forgejo, where Claude Code has no account and no token. Forgejo opens a pull request from a push (it calls this AGit), over the owner's SSH key that Claude Code already uses:

```
git push git@git.<domain>:<owner>/<repo>.git HEAD:refs/for/main/<topic> -o title="..." -o description="{base64}..."
```

A push to the same topic updates the pull request. The description needs base64 for more than one line. The owner's decision (2026-12-29): Claude Code still asks before each push, and only the owner merges.

Tested on 2026-12-29 on `carcosa` with one pull request and two pushes:
- All 21 required checks started without an approval and passed, for both commits, and each commit got one Claude review.
- No branch appeared in the repository. Forgejo marks the jobs as those of a fork, and by its source code (15.0.15) their token can only read. The token of a job on a branch can write.

Not tested: merging one, and a title that starts with `WIP:` for a draft. Forgejo's documentation says that `refs/draft` is ignored.

*Alternatives considered:*
- *The owner opens them in the web interface.* This works, but needs the owner for each one, and a branch whose jobs can write.
- *A token of the owner's account.* It could also merge into `main`.
- *An account of its own with read access.* It could push the same way, but each push would need the owner's approval before its checks run. It only separates the two once the owner's key is out of Claude Code's reach.

What is lost: the desktop app follows pull requests on GitHub only. To read the results of the checks, Claude Code needs a read-only token for the repository. Forgejo's API has no route for a job's log.

## Risks / Trade-offs

- [The key is added before GitHub's own commits are in Forgejo] → They disappear from `main` there. Tasks 4.1 and 4.4 compare both first. The commits stay in local clones and, for a while, in GitHub's reflog.
- [A mirror fails unnoticed, and GitHub goes stale] → Each run of ansible-forgejo prints the last push and its error. Nothing alerts on it. That needs a check of its own: comparing the public head of `main` with Forgejo's takes no secret beyond what the Pages workflow has.
- [GitHub replaces its host key] → Every push fails until `forgejo_known_hosts` is changed. That is intended.
- [Forgejo's administrator is taken over] → The mirror can publish or destroy the copy on GitHub. It reaches no other repository there.

## Rollback

Remove the deploy key on GitHub: pushes stop at once. Then delete the mirror in Forgejo and its entry in ansible-forgejo. What the first push deleted on GitHub has to be pushed again from a clone.
