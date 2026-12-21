## ADDED Requirements

### Requirement: Molecule runs production's release
Every molecule scenario SHALL use an init-enabled container image of the Ubuntu release production runs.

#### Scenario: Converging sshd
- **WHEN** the `sshd` scenario converges
- **THEN** it takes the same ML-KEM branch a production host takes
