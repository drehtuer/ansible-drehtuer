## ADDED Requirements

### Requirement: Chain of trust published in the parents
The `net` and `de` parent zones SHALL carry a DS record for each zone's KSK: `drehtuer.net. DS 43736 13 2 A2063E2191F71BD3F561C1D21E525F5291BCE400C5776A2670C470B23A11E5DD` and `drehtuer.de. DS 51108 13 2 8EB48A3A121749C1E543CE9DE7EB46B59B49A409387D265594BEC0EBD3A09FA0`, so validating resolvers return the zones' answers as secure. A replaced KSK MUST be served before its new DS is published.

#### Scenario: Validating resolver
- **WHEN** `delv @1.1.1.1 drehtuer.net A` or `delv @1.1.1.1 drehtuer.de A` is run
- **THEN** the answer is reported as fully validated
- **AND** a `dig +dnssec` query through the same resolver returns the AD flag

#### Scenario: Re-signing stops after the DS is live
- **WHEN** the served signatures approach expiry because re-signing stopped
- **THEN** the next run of the `nsd` role fails on its signature-expiry check before the zones turn bogus
