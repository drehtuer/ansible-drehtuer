## ADDED Requirements

### Requirement: Production SSH keys are checked
The SSH public keys that can log in to the production host SHALL be checked against the same strength policy and `badkeys` blocklist as the plain-text inventory keys, either by the security workflow or by a local `invoke` task, without committing any decrypted secret.

#### Scenario: A production key appears on a leak list
- **WHEN** a key authorized on `carcosa` is published on a compromised-key list
- **THEN** the check fails and names the file the key came from
