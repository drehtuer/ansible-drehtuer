## ADDED Requirements

### Requirement: DANE TLSA records for the mail host
Each zone SHALL publish a TLSA record at `_25._tcp.mail.<zone>` with usage 3, selector 1, matching type 1 (DANE-EE, SHA-256 of the leaf certificate's public key) matching the certificate served on port 25. The record SHALL only be published while the zone's DS is live in the parent, and a certificate key change MUST be preceded by publishing the matching TLSA.

#### Scenario: DANE-validating sender
- **WHEN** a sending server that validates DANE connects to `mail.drehtuer.net` or `mail.drehtuer.de` on port 25
- **THEN** the TLSA record validates with the AD flag and matches the presented certificate's key
- **AND** the TLS session is verified rather than opportunistic

#### Scenario: Certificate renewed
- **WHEN** the certificate is renewed with the key reused
- **THEN** the published TLSA records still match without any zone change
