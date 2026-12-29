# sshd Specification

## Purpose

Run a hardened OpenSSH server: per-host host keys from the vault, public-key-only login for unprivileged accounts, no forwarding, and a configuration that package drop-ins cannot weaken and that is validated before it is installed. The key-exchange list is specified by the `post-quantum-key-exchange` capability.

## Requirements

### Requirement: Host keys from the vault
The role SHALL deploy, for each type in `sshd.host_keys` (`ed25519`, `rsa`), the private key `roles/sshd/files/ssh_<hostname>_<type>_key.aes256`, decrypted to `/etc/ssh/ssh_<hostname>_<type>_key`, `root:root 0600`, so a rebuilt host keeps its host identity. `hostname` has no default; a missing key fails the run instead of being generated.

#### Scenario: Rebuilt host
- **GIVEN** a freshly installed host with new package-generated host keys
- **WHEN** the sshd role runs
- **THEN** sshd presents the host keys stored in the repository and clients see no host key change

### Requirement: Host keys are generated off-host and only stored encrypted
Host keys SHALL be produced with `roles/sshd/scripts/generate_keys.sh <hostname>` (Ed25519 and 4096-bit RSA), which keeps the plaintext in the gitignored `roles/sshd/keys/` and writes only vault-encrypted `*.aes256` files to `roles/sshd/files/`.

#### Scenario: New host
- **WHEN** keys are generated for a new host
- **THEN** only `files/ssh_<host>_ed25519_key.aes256` and `files/ssh_<host>_rsa_key.aes256` are added to git

#### Scenario: Host that already has keys
- **WHEN** the script runs for a host with encrypted keys
- **THEN** it stops without changing them, unless `--new` is given
- **AND** with `--new` both keys are generated anew, even when an old plaintext copy is still in `roles/sshd/keys/`

### Requirement: Screened moduli
The role SHALL install the repository's `moduli` file, from which small DH moduli are removed per the ssh-audit hardening guide, to `/etc/ssh/moduli`.

#### Scenario: Moduli deployed
- **WHEN** the sshd role runs
- **THEN** `/etc/ssh/moduli` matches the repository's file

### Requirement: Configuration validated before install
The role SHALL validate the rendered `sshd_config` with `sshd -t` before replacing `/etc/ssh/sshd_config`, creating `/run/sshd` first so validation works before the service has ever started, so that a broken configuration can never be installed and lock everyone out on the next restart.

#### Scenario: Invalid configuration
- **WHEN** the rendered configuration fails `sshd -t`
- **THEN** the existing `/etc/ssh/sshd_config` is left in place and the role fails

### Requirement: No drop-in include
The configuration SHALL NOT include `/etc/ssh/sshd_config.d/`, so drop-ins shipped by packages (such as cloud-init re-enabling password authentication) cannot weaken it.

#### Scenario: Package drop-in enabling passwords
- **GIVEN** a file in `/etc/ssh/sshd_config.d/` sets `PasswordAuthentication yes`
- **WHEN** a client attempts password authentication
- **THEN** the attempt is refused

### Requirement: Root login refused
The configuration SHALL set `PermitRootLogin no`; Ansible connects as an unprivileged account and escalates with sudo.

#### Scenario: Root login attempt
- **WHEN** a client tries to log in as `root` with any method
- **THEN** the login is refused

### Requirement: Public keys only
The configuration SHALL disable password, keyboard-interactive and empty-password authentication, leaving public-key authentication as the only method, with PAM still used for account and session handling.

#### Scenario: Password attempt
- **WHEN** a client offers a password for a valid account
- **THEN** sshd does not offer password or keyboard-interactive authentication and the login fails

### Requirement: No group restriction on login
The configuration SHALL NOT set `AllowGroups` or `AllowUsers`; any account with a valid shell and an authorized key may log in, since public-key-only login leaves no password to guess and a group list would only add a way to lock an account out.

#### Scenario: Account outside sudo
- **GIVEN** an account with a valid shell and an authorized key that is not in `sudo`
- **WHEN** it logs in with its key
- **THEN** the login succeeds

### Requirement: Forwarding disabled
The configuration SHALL disable TCP forwarding, agent forwarding, tunnelling, gateway ports and X11 forwarding, so that no account can tunnel past the loopback-only binding of PostgreSQL, Redis, the RSpamd controller and unbound.

#### Scenario: Local port forward
- **WHEN** a logged-in user requests `ssh -L 5432:127.0.0.1:5432`
- **THEN** the forwarding request is refused

### Requirement: Restricted algorithms and limits
The configuration SHALL restrict ciphers, MACs, host key, CA, host-based and public key algorithms to the ssh-audit hardening set, require RSA keys of at least 3072 bits (`RequiredRSASize 3072`), and limit `MaxAuthTries` to 3 and `LoginGraceTime` to 30 seconds.

#### Scenario: Short RSA key
- **WHEN** a client authenticates with a 2048-bit RSA key
- **THEN** the key is rejected

#### Scenario: Half-open connection
- **WHEN** a client connects and does not authenticate within 30 seconds
- **THEN** sshd closes the connection

### Requirement: Service enabled and restarted on change
The role SHALL keep the `ssh` service enabled and running and restart it when a host key, the moduli file or the configuration changes.

#### Scenario: Configuration change
- **WHEN** the rendered configuration changes
- **THEN** the `ssh` service is restarted with the new configuration

### Requirement: Forgejo's keys for git on the tunnel only
Where `forgejo` is defined, the configuration SHALL look up keys for `forgejo.user` with `forgejo keys` (`AuthorizedKeysCommand`, run as that user), and only on connections to the addresses in `dns.vpn.server`. For that user it SHALL ignore any `authorized_keys` file and refuse forwarding, a terminal and a user rc file. No other account SHALL be affected.

#### Scenario: Key known to Forgejo, through the tunnel
- **WHEN** `git` connects to a tunnel address with a key stored in Forgejo
- **THEN** the login succeeds and runs the key's forced command

#### Scenario: Same key on a public address
- **WHEN** `git` connects to any other address with that key
- **THEN** the login is refused

#### Scenario: Forgejo is down
- **WHEN** Forgejo does not answer
- **THEN** logins as `git` are refused and other accounts log in as before
