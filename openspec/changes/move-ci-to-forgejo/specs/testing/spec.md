## MODIFIED Requirements

### Requirement: CI runs the molecule scenarios
The CI matrix in `.forgejo/workflows/test.yml` SHALL list the roles with a scenario explicitly, since CI does not discover them; adding a scenario SHALL add the role to that list. The scenarios SHALL run on the `build` runner in rootless containers, never through a host Docker socket.

#### Scenario: Adding a scenario
- **WHEN** `roles/<role>/molecule/default/` is added
- **THEN** `invoke test-molecule` picks it up and the role is also added to the CI matrix

#### Scenario: Scenario in CI
- **WHEN** the `monitoring` scenario runs in CI
- **THEN** its systemd container starts under the runner's rootless container engine and the scenario passes as it does in the Dev Container
