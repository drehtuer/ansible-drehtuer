## MODIFIED Requirements

### Requirement: Renovate watches every pin
Renovate (`.github/renovate.json5`) SHALL watch every pinned version and open one pull request per dependency, moving all copies of a pin (role defaults, `production`, `testlab`, `inventories/test`) together. It reads container image `image`/`tag`/`digest` triples, `# renovate:` markers, `uv.lock`, `package-lock.json`, `requirements.yml`, the build container digest, GitHub Actions and `.pre-commit-config.yaml`. It informs and never deploys.

#### Scenario: Valheim mods
- **WHEN** a Valheim mod is released on Thunderstore
- **THEN** Renovate does not propose it; `invoke valheim-mods` checks those pins instead

#### Scenario: Nextcloud major versions
- **WHEN** more than one Nextcloud major is available
- **THEN** each major comes as its own pull request, since the role refuses to skip one

#### Scenario: Held collection
- **WHEN** a collection in `requirements.yml` has a new major release
- **THEN** Renovate offers it like any other release; no collection is held back
