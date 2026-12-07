## MODIFIED Requirements

### Requirement: No cleartext authentication
Dovecot SHALL refuse credentials on a connection that is not encrypted (`auth_allow_cleartext = no`), and SHALL offer only the `plain` and `login` mechanisms.

#### Scenario: Credentials before STARTTLS
- **WHEN** a ManageSieve client tries to authenticate before STARTTLS
- **THEN** Dovecot refuses the credentials

### Requirement: Domainless usernames
Dovecot SHALL strip the domain from every authentication request (`auth_username_format = %{user | username}`), for logins and for LMTP recipient lookups alike, so one account has one inbox whichever served domain mail is addressed to. The domain is discarded, not checked; which domains reach LMTP is decided by the `mail` role.

#### Scenario: Same account under every domain
- **WHEN** a client logs in as `user`, `user@drehtuer.net` or `user@drehtuer.de`
- **THEN** all three authenticate as the same account and open the same INBOX

#### Scenario: Foreign domain in the login
- **WHEN** a client logs in as `user@anything.example` with the right password
- **THEN** it authenticates as `user`, because the domain part is discarded

### Requirement: Pipe extension reserved for the role's scripts
`vnd.dovecot.pipe` SHALL be a global extension only, so scripts users upload over ManageSieve cannot call the pipe and only the role's own scripts in `/etc/dovecot/sieve` can. Pipe programs SHALL be looked up only in `/etc/dovecot/sieve-pipe`.

#### Scenario: User script uses the pipe
- **WHEN** a user uploads a script that requires `vnd.dovecot.pipe`
- **THEN** the script is rejected as using an unknown capability

## REMOVED Requirements

### Requirement: Configuration matches the installed Dovecot
**Reason**: No host runs Dovecot 2.3 any more, so the per-version template switch and the 2.3 template are removed.

**Migration**: Hosts must be on Ubuntu 26.04 (Dovecot 2.4) before the `imap` role runs; see "Dovecot 2.4 only".

## ADDED Requirements

### Requirement: Dovecot 2.4 only
The role SHALL configure Dovecot from the single 2.4 template and SHALL fail before writing `dovecot.conf` when `dovecot --version` (read even in check mode) reports a version below 2.4, since 2.3 cannot read a 2.4 configuration and a failed run is clearer than a Dovecot that will not start.

#### Scenario: Ubuntu 26.04
- **WHEN** `dovecot --version` reports 2.4
- **THEN** the 2.4 template is rendered

#### Scenario: Dovecot 2.3 host
- **GIVEN** a host still on Ubuntu 24.04 with Dovecot 2.3
- **WHEN** the role runs
- **THEN** it fails with a message naming the installed version, and the existing `dovecot.conf` is left untouched
