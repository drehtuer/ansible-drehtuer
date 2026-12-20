# Run Renovate ourselves against Forgejo

## Why

The hosted Renovate app does not support Forgejo, so once the repositories live there, Renovate has to run as our own job. Running it ourselves also removes a manual step. The hosted app cannot run commands, so `.github/renovate.json5` tells the reader to update the Nextcloud `checksum` and the Prometheus `checksums.amd64`/`checksums.arm64` by hand before merging. A self-hosted Renovate can fill them in with `postUpgradeTasks`.

## What Changes

- **Renovate runs as a scheduled workflow in ansible-forgejo,** using the Renovate container image pinned by digest, with `platform: forgejo` and Forgejo's API as the endpoint. Its credentials are secrets of ansible-forgejo, never of the repositories it updates:
  - a `renovate` bot account that can push `renovate/*` branches and open pull requests;
  - a read-only GitHub token for release lookups and release notes, so they stay within GitHub's API limits.
- **Checksums filled in automatically.** This repository gets a script that writes the upstream checksums for a pin, using the same upstream sources `tests/check_pins.py` reads. Renovate runs it as a `postUpgradeTasks` command for:
  - the Nextcloud and Prometheus pins;
  - the pins added by `add-forgejo`, `add-forgejo-runners` and `add-artifact-keeper`.
  - The self-hosted global configuration (in ansible-forgejo) allows exactly that command and nothing else.
- **The manual instructions go.** The "Update `checksum` by hand" and "Update `checksums.amd64` and `checksums.arm64` by hand" notes leave `.github/renovate.json5`. `invoke check-pins` stays as the independent check that the filled-in values match upstream.
- **Unchanged:**
  - `osvVulnerabilityAlerts`;
  - one pull request per dependency;
  - all copies of a pin moving together;
  - `.python-version` staying with the build container.
- **Maven lookups** can go through Artifact Keeper's proxies (`registryUrls`), so Renovate does not hit Maven Central's limits either.
- **The hosted app is switched off** on the GitHub mirror repositories (ansible-github), so the two never open competing pull requests.
- **No platform automerge.** Forgejo's automerge support in Renovate is incomplete, so if automerge is ever wanted, it is Renovate's own branch automerge, gated by the required checks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling-and-ci`:
  - "Renovate watches every pin" names the self-hosted Renovate on Forgejo and the checksums it fills in.
  - "Pinned checksums are checked against upstream" stays as the check behind it.

## Impact

- In this repository: `.github/renovate.json5` (`postUpgradeTasks`, the removed notes, `registryUrls`), a new checksum-update script next to `tests/check_pins.py`, and its tests.
- The workflow, the global configuration and the tokens live in ansible-forgejo. The app's removal from the mirrors is done in ansible-github.
- Renovate looks for its configuration in `.github/renovate.json5` on any platform. Confirm that against the Forgejo platform before moving or renaming the file.
- **Verified on `carcosa`'s Forgejo:** a Renovate pull request for a pinned release (Prometheus, say) arrives with the checksums filled in, and `invoke check-pins` passes on it.
- No host maintenance window.
- **Ordering:** after `add-forgejo` and `add-forgejo-runners`. Its pull requests need the required checks from `move-ci-to-forgejo`, so it goes live together with or after that change.
