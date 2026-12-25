# Spec Delta

## MODIFIED Requirements

### Requirement: Renovate watches every pin
Renovate, run self-hosted against Forgejo with `.github/renovate.json5`, SHALL watch every pinned version and open one pull request per dependency, moving all copies of a pin (role defaults, `production`, `testlab`, `inventories/test`) together. It reads container image `image`/`tag`/`digest` triples, `# renovate:` markers, `uv.lock`, `package-lock.json`, `requirements.yml`, the build container digest, workflow actions and `.pre-commit-config.yaml`. It informs and never deploys.

#### Scenario: Valheim mods
- **WHEN** a Valheim mod is released on Thunderstore
- **THEN** Renovate does not propose it; `invoke valheim-mods` checks those pins instead

#### Scenario: Nextcloud major versions
- **WHEN** more than one Nextcloud major is available
- **THEN** each major comes as its own pull request, since the role refuses to skip one

#### Scenario: Held collection
- **WHEN** a collection in `requirements.yml` has a new major release
- **THEN** Renovate offers it like any other release; no collection is held back

#### Scenario: No second Renovate on the mirror
- **WHEN** a pin can be updated
- **THEN** exactly one pull request is opened, on Forgejo; the GitHub mirror gets none

## ADDED Requirements

### Requirement: Renovate runs with its own scoped credentials
Renovate SHALL run as a scheduled job of ansible-forgejo, from a Renovate image pinned by digest, with `platform: forgejo`. It SHALL use a `renovate` account that can push only `renovate/*` branches and open pull requests, and that cannot merge or push tags, and a read-only GitHub token for lookups. Both tokens SHALL be secrets of ansible-forgejo and never of a repository Renovate updates.

#### Scenario: Workflow on an agent branch
- **WHEN** a workflow on an `agent/*` branch of this repository lists the available secrets
- **THEN** neither Renovate token is among them

#### Scenario: Renovate pushes to main
- **WHEN** Renovate tries to push to `main`
- **THEN** Forgejo refuses the push

#### Scenario: Renovate merges its own pull request
- **WHEN** Renovate tries to merge a pull request into `main`
- **THEN** Forgejo refuses the merge

#### Scenario: Renovate rebuilds its branch
- **WHEN** `main` has moved and Renovate force-pushes its `renovate/*` branch
- **THEN** Forgejo accepts the push

### Requirement: Renovate fills in pinned checksums
When a Renovate update moves a pin whose mapping holds `checksum` or `checksums`, Renovate SHALL run `uv run --script tests/check_pins.py --write` as a post-upgrade task. That command fills in the values upstream publishes, from the same `UPSTREAM` sources `invoke check-pins` reads, and the self-hosted configuration SHALL allow exactly that command.

#### Scenario: Prometheus bump
- **WHEN** Renovate opens a pull request moving the Prometheus pin
- **THEN** `checksums.amd64` and `checksums.arm64` in every touched file already match the new release, and the *Pinned checksums* check passes

#### Scenario: Pin without an upstream source
- **WHEN** the moved pin has a checksum but no entry in `UPSTREAM`
- **THEN** the post-upgrade task fails, Renovate reports an artifact error on the pull request, and the stale checksum is not presented as updated

#### Scenario: Any other command
- **WHEN** a repository configuration asks Renovate to run any other post-upgrade command
- **THEN** the self-hosted Renovate refuses it
