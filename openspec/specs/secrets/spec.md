# secrets Specification

## Purpose

Defines how private data is kept in the repository: always Ansible Vault encrypted, in one of three forms chosen by the shape of the content, with the vault password and all plaintext key material kept out of git.

## Requirements

### Requirement: Nothing unencrypted in git
Private data — passwords, tokens, private keys, personal names and email addresses, API secrets, SteamIDs — SHALL only be committed vault-encrypted. The vault password (`vault/secret.txt`) and plaintext key material (`roles/sshd/keys/`, `roles/nsd/keys/`, `roles/wireguard/keys/`, the testlab console credentials under `kvm/`) SHALL be gitignored and never committed, printed or logged.

#### Scenario: Staging a commit
- **WHEN** files are staged for a commit
- **THEN** nothing under `vault/`, `roles/sshd/keys/`, `roles/nsd/keys/`, `roles/wireguard/keys/`, `kvm/` or `log/` is included

### Requirement: Vault password location
The vault password SHALL be read from `vault/secret.txt`, named by `vault_password_file` in `ansible.cfg`, so every `ansible`/`ansible-playbook` run decrypts transparently without a prompt.

#### Scenario: Running a playbook
- **WHEN** `invoke run-playbook` loads an inventory with vaulted values
- **THEN** they are decrypted with the password from `vault/secret.txt`

#### Scenario: Running from a git worktree
- **WHEN** the Dev Container starts in a git worktree, which has no `vault/secret.txt` of its own
- **THEN** the main checkout's `vault/` is mounted there, and vaulted values decrypt as in the main checkout
- **AND** the shared git folder is mounted too, so the playbook can record the deployed commit

### Requirement: Every secret also kept in KeePass
Every vault-encrypted value and file in the repository SHALL also be kept in a KeePass database outside the repository: production secrets, those of `group_vars/all/` and the vault password in `carcosa.kdbx`; the testlab ones (`group_vars/testlab/`, the testlab hosts' `host_vars/` and SSH host keys) in `testlab.kdbx`. A secret added, changed or removed in the repository SHALL be changed in KeePass in the same step.

#### Scenario: Losing the vault password
- **WHEN** `vault/secret.txt` is lost with the workstation
- **THEN** the vault password and every secret it protects are still in the synced KeePass database

#### Scenario: Adding a secret
- **WHEN** a new `!vault` value or `*.aes256` file is committed
- **THEN** the same secret is in the matching KeePass database

#### Scenario: Checking KeePass against the repository
- **WHEN** `invoke keepass-sync` runs
- **THEN** it lists, by entry path and never by value, every secret the matching database lacks or holds with a different value, and fails if there is one
- **AND** it writes them only with `--apply`, through `keepassxc-cli`, and never removes an entry

### Requirement: KeePass layout follows the repository
KeePass groups SHALL follow the repository's paths. An inline value SHALL be an entry named after its key path, in the group named after its file. A vault-encrypted file SHALL be an entry in the group of its directory, with the decrypted content as an attachment of the same name. A list item SHALL be named by its `name`, or by its index where it has none or the name is a template. Vault passwords SHALL sit in a group of their own, `encryption`; the repository's is the entry `ansible-vault`.

#### Scenario: Looking up a value
- **WHEN** the password of Nextcloud's production database account is needed without Ansible
- **THEN** it is the entry `inventories/group_vars/production/cloud.yml/cloud.postgresql.nextcloud.password` in `carcosa.kdbx`

#### Scenario: Looking up a file
- **WHEN** carcosa's Ed25519 host key is needed without Ansible
- **THEN** it is the attachment of the entry `roles/sshd/files/ssh_carcosa_ed25519_key` in `carcosa.kdbx`

### Requirement: Inline vault values for mostly-public files
A variable file that is mostly non-secret structure SHALL keep its secret fields as inline `!vault |` values, so the structure stays readable and diffable and only the private values are hidden.

#### Scenario: Mail forwards
- **WHEN** `inventories/host_vars/carcosa/mail.yml` is read in the repository
- **THEN** the mailbox structure is plain text and only the personal forward addresses are vaulted

### Requirement: Whole-file vault for mostly-secret variable files
A variable file that is almost entirely secret SHALL be vault-encrypted whole with `ansible-vault encrypt`; Ansible decrypts it on load exactly as it does an inline value, so no role changes.

#### Scenario: Accounts on carcosa
- **WHEN** `inventories/host_vars/carcosa/users.yml` is opened in the repository
- **THEN** it begins with `$ANSIBLE_VAULT;1.1;AES256` and nothing in it is readable

### Requirement: Encrypted files for deployed file content
Content a role deploys as a file rather than reads as a variable SHALL be stored as a vault-encrypted `*.aes256` file and copied with `decrypt: true`. Such files SHALL be produced by the repository's scripts (`roles/sshd/scripts/generate_keys.sh`, `roles/spam/scripts/encrypt.sh`), which keep the plaintext in a gitignored directory.

#### Scenario: Deploying an encrypted file
- **WHEN** a role copies `files/<name>.aes256` with `decrypt: true`
- **THEN** the host receives the decrypted content and git only ever holds the ciphertext

### Requirement: Pre-generated SSH host keys
Each host's SSH host keys SHALL be generated on the controller with `roles/sshd/scripts/generate_keys.sh <hostname>` and committed only as `roles/sshd/files/ssh_<hostname>_<type>_key.aes256`. The `sshd` role SHALL copy them by content, so a replaced key is deployed by `copy`'s own comparison and no checksum is recorded in the inventory.

#### Scenario: Rebuilding a host
- **WHEN** a host is rebuilt from scratch
- **THEN** it presents the same host keys as before, and clients' `known_hosts` entries stay valid

#### Scenario: Replacing a host key
- **WHEN** the encrypted key file for a host is regenerated
- **THEN** the next `sshd` run deploys the new key and restarts sshd

### Requirement: Production secrets stay off test machines
Credentials SHALL be defined per environment in `group_vars/production/` or `group_vars/testlab/` (or the host's `host_vars/`), never in `group_vars/all/`, so a production secret is never sent to a test host.

#### Scenario: Deploying to the lab
- **WHEN** a playbook runs with `--hosts=yuggoth`
- **THEN** none of the production credentials are loaded for that host

### Requirement: Credentials are hidden per task, not per argument
A task whose diff or output would print a credential SHALL set `no_log: true` on the task. `no_log` SHALL NOT be set on an argument-spec option, because it makes role validation fail outright against an inline `!vault` value.

#### Scenario: Valheim server secrets
- **WHEN** the Valheim join password and admin IDs are deployed
- **THEN** they are written to a `0600` `server.env` by a `no_log` task and do not appear in the playbook output

#### Scenario: Vaulted value passed to a role
- **WHEN** an argument-spec option receives an inline `!vault` value
- **THEN** role validation passes because the option carries no `no_log`
