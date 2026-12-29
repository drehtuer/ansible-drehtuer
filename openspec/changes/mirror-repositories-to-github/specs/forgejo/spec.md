## MODIFIED Requirements

### Requirement: Push mirrors without credentials here
Push mirroring SHALL be enabled on the server. The mirrors themselves are ansible-forgejo's to set up, per repository. A push mirror SHALL authenticate with an SSH key pair that Forgejo generates, whose public half is a deploy key of the one target repository. No credential of a push mirror SHALL be stored in this repository or given to a CI job.

#### Scenario: Inventory review
- **WHEN** the inventories of this repository are searched for a GitHub token
- **THEN** none is found, and the mirror still pushes to GitHub

#### Scenario: Only the named branches are published
- **WHEN** a branch that the mirror does not name is pushed to Forgejo
- **THEN** it does not appear on GitHub

## ADDED Requirements

### Requirement: Pinned host keys for push mirrors
The role SHALL write the host keys of the push mirrors' targets to `.ssh/known_hosts` in Forgejo's work path, owned by `root` and readable for Forgejo. Forgejo accepts any key of a host it does not know, so a target without a pinned key would be trusted unseen.

#### Scenario: Another host answers for GitHub
- **WHEN** the host that answers as `github.com` shows another key than the pinned one
- **THEN** the push fails, nothing is sent, and the mirror's last error names the changed host key
