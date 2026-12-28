## REMOVED Requirements

### Requirement: Git over HTTPS only
**Reason**: Git is served over SSH as well.
**Migration**: None. HTTPS clone URLs and tokens keep working.

## ADDED Requirements

### Requirement: Git over HTTPS and SSH
Forgejo SHALL offer HTTPS and SSH clone URLs. SSH SHALL go through the system `sshd` on port 22; Forgejo's built-in SSH server SHALL stay off, and Forgejo SHALL NOT write an `authorized_keys` file. The user `git` SHALL have a login shell, which `sshd` needs to run a key's forced command, and no password.

#### Scenario: Clone over SSH
- **GIVEN** an account whose SSH key is stored in Forgejo
- **WHEN** a WireGuard peer clones `git@git.<domain>:<owner>/<repo>.git` with that key
- **THEN** the clone succeeds for a repository the account may read, and is refused for any other

#### Scenario: Shell attempt
- **WHEN** the same key is used for `ssh git@git.<domain>` with or without a command
- **THEN** Forgejo answers and no shell or other command runs

#### Scenario: Listening ports
- **WHEN** the listening sockets of the host are listed
- **THEN** Forgejo listens on its loopback HTTP port only
