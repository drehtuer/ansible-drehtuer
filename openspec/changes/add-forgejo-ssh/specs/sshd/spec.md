## ADDED Requirements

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
