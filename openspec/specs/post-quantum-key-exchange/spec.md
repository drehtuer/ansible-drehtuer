# post-quantum-key-exchange Specification

## Purpose

Protects traffic recorded today against decryption by a future quantum computer, by offering a hybrid post-quantum key exchange on every TLS service and on SSH wherever the installed software supports it.

## Requirements

### Requirement: Hybrid, never post-quantum alone
Every post-quantum key exchange offered SHALL be a hybrid that pairs X25519 with a post-quantum KEM, so a session stays secure as long as either half holds.

#### Scenario: Groups offered
- **WHEN** the configured groups and algorithms are listed
- **THEN** every post-quantum entry is `X25519MLKEM768`, `mlkem768x25519-sha256` or `sntrup761x25519-sha512@openssh.com`, and none is a KEM alone

### Requirement: Each role asks the installed software
`http`, `mail` and `imap` SHALL install `openssl` and run `openssl list -kem-algorithms`; `sshd` SHALL run `ssh -Q kex`. A role SHALL write the post-quantum setting only where that answer includes the hybrid, and SHALL run the check in check mode too, so a drift check renders the same file as a real run.

#### Scenario: Host without ML-KEM
- **WHEN** a role runs on a host whose OpenSSL lacks `X25519MLKEM768` (Ubuntu 24.04)
- **THEN** the post-quantum group is not written and the service keeps its classical default, because naming an unknown group stops nginx and sshd from starting

#### Scenario: Host with ML-KEM
- **WHEN** it runs on Ubuntu 26.04
- **THEN** the hybrid setting is written

### Requirement: HTTPS and IMAPS groups
Where supported, nginx (`ssl_ecdh_curve`, in `conf.d/tls_groups.conf`) and Dovecot (`ssl_curve_list`) SHALL use the group list `X25519MLKEM768/X25519:secp256r1/X448:secp384r1:secp521r1`, OpenSSL 3.5's default written down so it no longer depends on a distribution default. Clients without the hybrid SHALL get the classical group they got before.

#### Scenario: Hybrid client on 443 or 993
- **WHEN** a TLS 1.3 client offers only `X25519MLKEM768`
- **THEN** the handshake negotiates `X25519MLKEM768`

#### Scenario: Classical client
- **WHEN** a client offers only X25519, P-256 or P-384, or uses TLS 1.2
- **THEN** it negotiates that group or ECDHE as before

### Requirement: SMTP in both directions
Where supported, Postfix SHALL set `tls_eecdh_auto_curves = X25519MLKEM768 X25519 X448 prime256v1 secp384r1 secp521r1`, which applies to inbound SMTP on 25 and 587 and to outbound deliveries. This is required because Postfix passes its own group list to OpenSSL rather than OpenSSL's default, and its built-in list has no post-quantum group.

#### Scenario: Hybrid client on 25 or 587
- **WHEN** a client offering only `X25519MLKEM768` connects with STARTTLS
- **THEN** the handshake negotiates `X25519MLKEM768` instead of failing

#### Scenario: Receiver without the hybrid
- **WHEN** Postfix delivers to a server that does not support the hybrid
- **THEN** the server selects a classical group, at worst after one HelloRetryRequest

### Requirement: SSH key exchange has no classical fallback
sshd's `KexAlgorithms` SHALL be `mlkem768x25519-sha256` (only where `ssh -Q kex` lists it) followed by `sntrup761x25519-sha512@openssh.com`, and nothing else: no curve25519, DH or GSSAPI fallback. A client that supports neither hybrid SHALL be refused rather than silently downgraded.

#### Scenario: Client older than OpenSSH 9.0
- **WHEN** a client offering only `curve25519-sha256` connects
- **THEN** it is refused and sshd logs "Unable to negotiate ... no matching key exchange method found. Their offer: ..."

#### Scenario: Current client
- **WHEN** an OpenSSH 10 client connects to a 26.04 host
- **THEN** it negotiates `mlkem768x25519-sha256`

### Requirement: WireGuard preshared keys
Every WireGuard peer SHALL carry a preshared key (`preshared_key` is required by the role's argument spec), WireGuard's own post-quantum measure: a recorded handshake cannot be decrypted without it.

#### Scenario: Peer without a PSK
- **WHEN** a peer is defined without `preshared_key`
- **THEN** the `wireguard` role fails argument validation

### Requirement: Signatures are out of scope until a standard exists
Certificates, SSH host and user keys, DKIM keys and DNSSEC signatures SHALL stay classical while no deployable post-quantum option exists for them; this capability covers key exchange only.

#### Scenario: Reviewing the TLS certificate
- **WHEN** the certificate's key type is checked
- **THEN** it is ECDSA P-384 from Let's Encrypt, not ML-DSA
