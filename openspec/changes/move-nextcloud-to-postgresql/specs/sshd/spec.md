## MODIFIED Requirements

### Requirement: Forwarding disabled
The configuration SHALL disable TCP forwarding, agent forwarding, tunnelling, gateway ports and X11 forwarding, so that no account can tunnel past the loopback-only binding of PostgreSQL, Redis, the RSpamd controller and unbound.

#### Scenario: Local port forward
- **WHEN** a logged-in user requests `ssh -L 5432:127.0.0.1:5432`
- **THEN** the forwarding request is refused
