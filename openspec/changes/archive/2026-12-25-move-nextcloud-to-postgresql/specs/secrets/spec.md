## MODIFIED Requirements

### Requirement: KeePass layout follows the repository
KeePass groups SHALL follow the repository's paths. An inline value SHALL be an entry named after its key path, in the group named after its file. A vault-encrypted file SHALL be an entry in the group of its directory, with the decrypted content as an attachment of the same name. A list item SHALL be named by its `name`, or by its index where it has none or the name is a template. Vault passwords SHALL sit in a group of their own, `encryption`; the repository's is the entry `ansible-vault`.

#### Scenario: Looking up a value
- **WHEN** the password of Nextcloud's production database account is needed without Ansible
- **THEN** it is the entry `inventories/group_vars/production/cloud.yml/cloud.postgresql.nextcloud.password` in `carcosa.kdbx`

#### Scenario: Looking up a file
- **WHEN** carcosa's Ed25519 host key is needed without Ansible
- **THEN** it is the attachment of the entry `roles/sshd/files/ssh_carcosa_ed25519_key` in `carcosa.kdbx`
