## ADDED Requirements

### Requirement: Authenticated mail may only carry a header From its login owns
For mail from a SASL-authenticated client, RSpamd SHALL refuse the message unless the header `From:` address is owned by the login, using the same ownership as `/etc/sender_logins` (an account owns its address on every served domain and every alias its forwards lead to). Unauthenticated mail SHALL NOT be affected.

#### Scenario: Own address or owned alias
- **WHEN** an authenticated account sends with header `From:` its own address, or an alias it owns while the envelope names the account
- **THEN** the message is accepted and DKIM-signed

#### Scenario: Another address on a served domain
- **WHEN** an authenticated account sends with its own envelope sender, or a null one, and header `From:` an address it does not own
- **THEN** the message is rejected and not signed

#### Scenario: Unauthenticated local sender
- **WHEN** a local service submits without a login
- **THEN** the header `From:` is not checked against any login
