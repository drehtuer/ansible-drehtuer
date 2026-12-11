# Spec Delta

## ADDED Requirements

### Requirement: Key options per authorized_keys entry
An entry of `users.authorized_keys` MAY carry `key_options`, which the role SHALL apply to every key in that entry, so an account whose keys must be restricted (a forced command, `from=`, `restrict`) is still managed here and stays authoritative. An entry without `key_options` SHALL be written exactly as before.

#### Scenario: Restricted account
- **WHEN** the entry for `agent-attach` sets `key_options` to `restrict,pty,command="...",from="..."`
- **THEN** each of its keys is written to `authorized_keys` with those options, and a second run reports no change

#### Scenario: Existing accounts
- **WHEN** the role runs with the production inventory, where no other entry sets `key_options`
- **THEN** every other `authorized_keys` file is unchanged
