# Design

## Context

See `proposal.md` for why. Today the hosted Renovate app reads `.github/renovate.json5`:
- `customManagers` handle the `# renovate:` markers.
- `packageRules` tell the reader, through `prBodyNotes`, to update the Nextcloud `checksum` and the Prometheus `checksums.amd64`/`checksums.arm64` by hand.

`tests/check_pins.py` already knows where upstream publishes each checksum (the `UPSTREAM` table: Nextcloud's `.sha256`, Prometheus's `sha256sums.txt`). It finds every pin by its `# renovate: ... depName=` comment above a `version:` key, and `invoke check-pins` runs it in CI. Nothing in the repository uses automerge.

## Goals / Non-Goals

**Goals:**
- Renovate keeps working after the repositories move to Forgejo, with no change in what it proposes.
- A Renovate pull request for a pinned release arrives complete, checksums included.
- Renovate's credentials never become visible to workflows in the repositories it updates.

**Non-Goals:**
- Automerge of any kind.
- Running Renovate on the GitHub mirrors.
- Changing which dependencies are held or grouped.

## Decisions

**Renovate runs in ansible-forgejo, not here.**
- A scheduled workflow there (hourly) runs the Renovate image pinned by digest, on a `build` runner.
- The global configuration (`platform: forgejo`, `endpoint: https://git.<domain>/api/v1`, `autodiscover` limited to the owner's repositories, `allowedCommands`) lives there with the tokens.
- `onboarding: false` and `requireConfig: 'required'`: a repository without a Renovate configuration is left alone, instead of getting a pull request that offers one.
- ansible-forgejo is private. On the lab `renovate` could read it while it was public, and gets 404 since it is private.
- *Alternative:* a workflow in each repository. Rejected, because the tokens would then be secrets of those repositories, and agents push branches in them.

**Checksums come from `tests/check_pins.py --write`, not a second script.**
- The write mode reuses `UPSTREAM` and the pin discovery, and replaces the values in place, preserving the YAML formatting line by line (the same line numbers the check reports).
- One table of upstream sources means a pin cannot be checkable but not writable, or the other way round.
- `allowedCommands` is the single pattern `^uv run --script tests/check_pins\.py --write$`.
- `postUpgradeTasks.fileFilters` covers `roles/**` and `inventories/**`, the roots the script walks.
- *Alternative:* `customManagers` with a regex `currentDigest`. Rejected: Renovate has no datasource that returns these per-architecture tarball checksums.

**The slim image, with the tools installed on demand.** Renovate's `full` image has Python and `uv` but is 10.4 GB. The default image is 1.9 GB and has neither. `postUpgradeTasks.installTools: {python: {}, uv: {}}` installs both before the command runs; `uv` alone fails with "parent tool not installed", because it is installed with Python's pip. The versions come from lookups that need the GitHub token (Python's failed without it: rate limit), so the lab run set `constraints: {python: '3.14.2'}` in the global configuration instead. Task 3.2 checks that it works with the token and without the constraint.

**The post-upgrade task brings its own PyYAML.** `check_pins.py` imports `yaml`, which neither image has. The script declares the dependency in an inline metadata block (PEP 723), pinned to an exact version, and `uv run --script` provides it. That needs neither an image layer of our own in ansible-forgejo nor a second, YAML-free way of finding pins. In CI and the Dev Container the block is a comment, and PyYAML comes from `uv.lock` as before.

**What `renovate` may do is set by the repository's rules, not by its token.** The account needs write access to push branches. Four settings limit it (measured in "Lab results"):
- *Branches.* Renovate force-pushes to rebuild a branch, and Forgejo refuses a force push and a deletion on any branch a protection rule matches, also for an account on the push whitelist. No option in the rule changes that. So `renovate/*` must have **no** rule, and the catch-all rule of `move-ci-to-forgejo` has to leave it out. Forgejo's patterns cannot say "everything except", so the exception is spelled out letter by letter:
  `{zz,[!r]**,r[!e]**,re[!n]**,ren[!o]**,reno[!v]**,renov[!a]**,renova[!t]**,renovat[!e]**,renovate[!/]**,r,re,ren,reno,renov,renova,renovat,renovate}`
- *Merging.* A push whitelist does not limit merging: with only that, `renovate` merged its own pull request. The rule on `main` needs the merge whitelist (`enable_merge_whitelist`, owner only) as well.
- *Tags.* Without a tag rule `renovate` could push a tag. A tag protection `*` for the owner only stops it.
- *Everyone else.* A branch without a rule is open to every account with write access: a second account with write access could push `renovate/evil`. So only the owner, `renovate` and `pages`, which has to push `gh-pages`, may have it. The `pages` token stays in ansible-forgejo and is used by code from `main` only. `agent` has read access and works from a fork (`add-agent-worker`), which fits; the write access `move-ci-to-forgejo` still plans for it does not.
- *Remaining risk.* The automatic token of a job on a branch of this repository can presumably write to `renovate/*` too (not tested here; `move-ci-to-forgejo` 1.4 found that only a matching rule keeps it off a branch). Those jobs run the owner's and Renovate's branches only. To decide in `move-ci-to-forgejo`, whose spec says that no rule lets this token write.
- *Alternative:* Renovate working from a fork (`forkToken`). Rejected: Renovate 45.53.0 supports it on GitHub only.

**Configuration file stays at `.github/renovate.json5`.** Renovate looks for its configuration in a list of locations that includes `.github/renovate.json5` on every platform. Keeping the file avoids touching every reference to it (the `tooling-and-ci` spec, `tests/check_pins.py`'s docstring, the documentation). The first task confirms Forgejo is no exception.

**The manual notes go and the check stays.** The two `prBodyNotes` about updating checksums by hand are removed. The KeeWeb note on Nextcloud stays. `invoke check-pins` stays in CI as the independent check that the written values match upstream.

**Lookups through the cache where it helps.** Maven lookups use Artifact Keeper's `maven` virtual repository as `registryUrls` once `add-artifact-keeper` is live, so Renovate's lookups do not count against Maven Central's per-IP limit. GitHub release lookups use the read-only token. Until then, Renovate uses the public registries.

**No platform automerge.** Renovate's Forgejo automerge support is incomplete, and nothing here automerges today. If automerge is ever wanted, it is Renovate's own branch automerge, gated by the required checks.

**The hosted app is removed from the GitHub mirrors** by ansible-github, in the same step that switches the mirrors' pull requests off. Otherwise both would propose the same update.

## Lab results

Measured on `hastur` with Forgejo 15.0.15, forgejo-runner 13.3.0 and Renovate 45.53.0 (`ghcr.io/renovatebot/renovate`, digest `sha256:f5477237…`), run as a workflow of a lab `ansible-forgejo` on the `build` runner, without a GitHub token.

- **Configuration.** Renovate logged `Found .github/renovate.json5 config file`, left the repository without a configuration alone, and finished in about 50 seconds.
- **Same dependencies as the hosted app** (its Dependency Dashboard against the lab's). Missing on the lab were only the ones whose lookup needs the GitHub token (`actions/cache`, Prometheus, Nextcloud, Artifact Keeper) and the workflow files, which the lab copy left out. The proposed *updates* of those are not compared yet.
- **Checksums.** With forgejo-runner set back to 13.2.0 in all four files, the pull request moved the version and both checksums in each of them, and `check_pins.py` on its branch reported 19 pins and 0 problems. The command corrects every pin that is wrong, not only the one being moved.
- **Any other command.** With `commands: ['id']` Renovate did not run it, wrote an "Artifact update problem" comment that names the command, and set the failing status `renovate/artifacts`. Once the command was put back, the next run repaired the branch and removed the comment.
- **Tokens.** A workflow in the updated repository saw `secrets.RENOVATE_TOKEN` empty, and only Forgejo's automatic tokens in the list of secrets.
- **Branches.** With the rule above, `renovate` was refused on `main`, `x/y`, `fix2`, `agent/x`, `zz`, `r`, `re`, `rex`, `ren/x`, `renovate`, `renovatex`, `renovate2/x`, `Renovate/x` and `a/b/c`, and could create, force-push and delete `renovate/t`.
- **`main`.** With the merge whitelist, `renovate` got "User not allowed to merge PR", and could not write a file to `main` or change the rule. The owner merged the same pull request.
- **Label.** Renovate does not create `dependencies` on Forgejo. The label was missing from the first pull request, and set once the repository had it.
- **Two pull requests an hour.** Renovate's default limit holds back further ones and lists them in the Dependency Dashboard, as the hosted app does.

The configuration that ran, without what only the lab needed (its own CA, the Python constraint, the lifted hourly limit). In ansible-forgejo, `renovate/config.js`:

```js
module.exports = {
  platform: 'forgejo',
  endpoint: 'https://git.<domain>/api/v1/',
  gitAuthor: 'Renovate <renovate@noreply.git.<domain>>',
  autodiscover: true,
  autodiscoverFilter: ['<owner>/*'],
  onboarding: false,
  requireConfig: 'required',
  allowedCommands: ['^uv run --script tests/check_pins\\.py --write$'],
};
```

and in the workflow, on `schedule` and `workflow_dispatch`, with `concurrency: {group: renovate, cancel-in-progress: false}`, the image as the job's `container` and:

```yaml
env:
  RENOVATE_CONFIG_FILE: renovate/config.js
  RENOVATE_TOKEN: ${{ secrets.RENOVATE_TOKEN }}
  # not tested on the lab
  RENOVATE_GITHUB_COM_TOKEN: ${{ secrets.RENOVATE_GITHUB_TOKEN }}
```

The Forgejo token had the scopes `write:repository`, `write:issue`, `read:user` and `read:organization`.

The rule for this repository's pins, for task 4.2:

```js
{
  matchPackageNames: [
    'artifact-keeper/artifact-keeper',
    'forgejo/forgejo',
    'forgejo/runner',
    'nextcloud/server',
    'prometheus/prometheus',
  ],
  postUpgradeTasks: {
    commands: ['uv run --script tests/check_pins.py --write'],
    fileFilters: ['roles/**', 'inventories/**'],
    executionMode: 'branch',
    installTools: {python: {}, uv: {}},
  },
},
```

## Risks / Trade-offs

- [A broken upstream checksum file produces a pull request with a wrong value] → `invoke check-pins` compares against upstream independently on the pull request. A wrong write fails the required check.
- [Renovate's image changes how post-upgrade tasks run] → The image is pinned by digest, and its update is itself a Renovate pull request that runs the checks.
- [The scheduled job is silently not running] → ansible-forgejo reports the job's last success. The `tooling-and-ci` scenario "No second Renovate on the mirror" is checked once after the switch.

## Migration Plan

1. Add `--write` to `tests/check_pins.py`. Until step 4 it is run by hand on a Renovate branch.
2. Run the self-hosted Renovate on Forgejo in dry-run mode, then live.
3. Remove the hosted app from the mirrors.
4. Add the `postUpgradeTasks` and drop the manual notes. Not earlier: Renovate does not ignore a command its configuration does not allow. It logs a warning and records an artifact error (`execute-post-upgrade-commands.js`), so every update of a pin with a checksum would carry one while the hosted app still runs.

Rollback: reinstall the hosted app on the mirrors and restore the notes.
