## MODIFIED Requirements

### Requirement: SSH public key policy
The security workflow and `invoke check-ssh-keys` SHALL extract every SSH public key from the tracked plain-text files under `inventories/` (`tests/extract-ssh-keys.sh`, failing when it finds none) and check them with `tests/check-ssh-keys.sh`: Ed25519 or ECDSA (FIDO variants included) or RSA of at least 3072 bits, and absent from the `badkeys` blocklist refreshed on every run. Keys SHALL be named by their file only, and CI SHALL NOT decrypt vaulted files.

#### Scenario: Weekly run
- **WHEN** the scheduled run finds a key that a newly published leak list contains
- **THEN** the job fails although the repository did not change

## ADDED Requirements

### Requirement: Production SSH keys are checked locally
`invoke check-ssh-keys` SHALL apply the same policy to the keys in vaulted inventory files, those that can log in to `carcosa` among them. It SHALL fail when such a file does not decrypt or none of them holds a key. Of the decrypted content, only the public keys SHALL be written to disk.

#### Scenario: A production key appears on a leak list
- **WHEN** a key authorized on `carcosa` is on a compromised-key list and `invoke check-ssh-keys` runs
- **THEN** the check fails and names the vaulted file the key came from

#### Scenario: No vault password
- **WHEN** `invoke check-ssh-keys` runs without the vault password
- **THEN** it fails instead of passing on the plain-text keys alone
