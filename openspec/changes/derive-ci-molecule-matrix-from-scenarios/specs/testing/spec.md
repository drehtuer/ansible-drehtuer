## MODIFIED Requirements

### Requirement: CI runs the molecule scenarios
CI SHALL discover the roles with a molecule scenario the same way `invoke test-molecule` does and run one molecule job per discovered role, so adding `roles/<role>/molecule/default/` is all it takes for CI to test it.

#### Scenario: Adding a scenario
- **WHEN** `roles/<role>/molecule/default/` is added
- **THEN** both `invoke test-molecule` and the CI matrix include the role without any other edit
