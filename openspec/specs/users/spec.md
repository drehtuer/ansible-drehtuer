# users Specification

## Purpose

Manage the local accounts, their groups, passwords and SSH authorized keys, and the passwordless sudo that Ansible's own non-interactive escalation depends on.

## Requirements

### Requirement: Groups exist before accounts
The role SHALL create every primary group and every supplementary group named in `users.users` before creating the accounts.

#### Scenario: New supplementary group
- **GIVEN** an account lists `docker` in its `groups` and no such group exists
- **WHEN** the users role runs
- **THEN** the group is created and the account is added to it

### Requirement: Accounts from the inventory
The role SHALL create or update each account in `users.users` with its primary group, supplementary groups, shell, home directory setting and password hash (`*` disables password login). The real accounts, hashes and keys are vault-encrypted in the inventory.

#### Scenario: Account created
- **WHEN** the users role runs with an account listed in `users.users`
- **THEN** that account exists with the listed shell, groups and password hash

### Requirement: Supplementary groups are authoritative
The role SHALL set supplementary groups non-appending, so a group dropped from the inventory is removed from the account.

#### Scenario: Group removed from inventory
- **GIVEN** an account is in `docker` on the host and `docker` is removed from its `groups`
- **WHEN** the users role runs
- **THEN** the account is no longer a member of `docker`

### Requirement: Single owner of group membership
The users role SHALL be the only role that adds accounts to groups; no other role may grant group membership (for example, Docker group access is granted by listing `docker` here, not by the docker role), because two writers of the same field leave neither authoritative.

#### Scenario: Role needs a group member
- **WHEN** another role needs an account in its service group
- **THEN** the membership is declared in `users.users[].groups`, not in that role

### Requirement: Authorized keys are authoritative
With `users.authorized_keys_exclusive` true (the default) the role SHALL write each account's `authorized_keys` exclusively, so a key removed from the inventory is revoked on the host.

#### Scenario: Key revoked
- **GIVEN** a key is removed from an account's entry in `users.authorized_keys`
- **WHEN** the users role runs
- **THEN** that key is no longer in the account's `authorized_keys`

### Requirement: One authorized_keys entry per account
`users.authorized_keys` SHALL hold exactly one entry per account, carrying every key that account may use separated by newlines. Because each entry is applied exclusively, a second entry for the same account replaces the first instead of adding to it, which leaves only the last key valid and reports a change on every run; on a host without a console that is a lockout.

#### Scenario: Two keys for one account
- **WHEN** an account needs two keys
- **THEN** both keys are listed in a single entry, separated by a newline
- **AND** a second run reports no change

### Requirement: Passwordless sudo for the sudo group
When `users.sudo_nopasswd` is true (the default) the role SHALL install `/etc/sudoers.d/sudo_nopasswd` granting `%sudo ALL=(ALL) NOPASSWD: ALL`, mode `0440`, validated with `visudo -cf` before it is installed. Ansible logs in unprivileged and escalates non-interactively, so disabling this means passing a become password on every run.

#### Scenario: Escalation
- **WHEN** Ansible connects as a member of `sudo` after the role has run
- **THEN** it escalates to root without a password prompt

#### Scenario: Invalid sudoers content
- **WHEN** the rendered sudoers file fails `visudo -cf`
- **THEN** it is not installed and the role fails
