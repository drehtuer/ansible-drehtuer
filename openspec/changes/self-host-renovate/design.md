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
- *Alternative:* a workflow in each repository. Rejected, because the tokens would then be secrets of those repositories, and agents push branches in them.

**Checksums come from `tests/check_pins.py --write`, not a second script.**
- The write mode reuses `UPSTREAM` and the pin discovery, and replaces the values in place, preserving the YAML formatting line by line (the same line numbers the check reports).
- One table of upstream sources means a pin cannot be checkable but not writable, or the other way round.
- `allowedCommands` is the single pattern `^python3 tests/check_pins\.py --write$`.
- `postUpgradeTasks.fileFilters` covers `roles/**` and `inventories/**`, the roots the script walks.
- *Alternative:* `customManagers` with a regex `currentDigest`. Rejected: Renovate has no datasource that returns these per-architecture tarball checksums.

**The post-upgrade task needs Python with PyYAML in Renovate's image.** `check_pins.py` imports `yaml`. Renovate's full image ships Python, but PyYAML is not guaranteed. Options, to be settled in the first task:
- (a) the full image already has PyYAML;
- (b) a thin image layer in ansible-forgejo adds `python3-yaml`, pinned and kept current by Renovate itself;
- (c) the write mode avoids PyYAML by editing lines with the same regex the pin discovery uses.

The command allowed in `allowedCommands` stays the same in all three cases.

**Configuration file stays at `.github/renovate.json5`.** Renovate looks for its configuration in a list of locations that includes `.github/renovate.json5` on every platform. Keeping the file avoids touching every reference to it (the `tooling-and-ci` spec, `tests/check_pins.py`'s docstring, the documentation). The first task confirms Forgejo is no exception.

**The manual notes go and the check stays.** The two `prBodyNotes` about updating checksums by hand are removed. The KeeWeb note on Nextcloud stays. `invoke check-pins` stays in CI as the independent check that the written values match upstream.

**Lookups through the cache where it helps.** Maven lookups use Artifact Keeper's `maven` virtual repository as `registryUrls` once `add-artifact-keeper` is live, so Renovate's lookups do not count against Maven Central's per-IP limit. GitHub release lookups use the read-only token. Until then, Renovate uses the public registries.

**No platform automerge.** Renovate's Forgejo automerge support is incomplete, and nothing here automerges today. If automerge is ever wanted, it is Renovate's own branch automerge, gated by the required checks.

**The hosted app is removed from the GitHub mirrors** by ansible-github, in the same step that switches the mirrors' pull requests off. Otherwise both would propose the same update.

## Risks / Trade-offs

- [A broken upstream checksum file produces a pull request with a wrong value] → `invoke check-pins` compares against upstream independently on the pull request. A wrong write fails the required check.
- [Renovate's image changes how post-upgrade tasks run] → The image is pinned by digest, and its update is itself a Renovate pull request that runs the checks.
- [The scheduled job is silently not running] → ansible-forgejo reports the job's last success. The `tooling-and-ci` scenario "No second Renovate on the mirror" is checked once after the switch.

## Migration Plan

1. Add `--write` to `tests/check_pins.py` and the `postUpgradeTasks` here. This is harmless while the hosted app still runs: it ignores post-upgrade tasks.
2. Run the self-hosted Renovate on Forgejo in dry-run mode, then live.
3. Remove the hosted app from the mirrors and drop the manual notes.

Rollback: reinstall the hosted app on the mirrors and restore the notes.
