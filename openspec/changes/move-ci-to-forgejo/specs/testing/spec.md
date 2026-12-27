## ADDED Requirements

### Requirement: Molecule jobs keep container storage in memory
The container engine of a molecule job SHALL keep its images and containers in memory, with a size limit that keeps the jobs running at once below the runner's memory limit.

#### Scenario: Two scenarios at once
- **WHEN** two scenarios run at once in CI
- **THEN** the storage of each engine is a memory file system, and no process is killed for lack of memory

## MODIFIED Requirements

### Requirement: CI runs the molecule scenarios
CI SHALL discover the roles with a molecule scenario the same way `invoke test-molecule` does and run one molecule job per discovered role, so adding `roles/<role>/molecule/default/` is all it takes for CI to test it. The jobs SHALL run in `.forgejo/workflows/test.yml` on the `molecule` runner, against a container engine started inside the job container, never through an engine socket from the host. No other job SHALL use that runner.

#### Scenario: Adding a scenario
- **WHEN** `roles/<role>/molecule/default/` is added
- **THEN** both `invoke test-molecule` and the CI matrix include the role without any other edit

#### Scenario: Scenario in CI
- **WHEN** the `monitoring` scenario runs in CI
- **THEN** its systemd container starts under the engine nested in the job container, the job container has no host engine socket, and the scenario passes as it does in the Dev Container
