## ADDED Requirements

### Requirement: Day-2 runbook
The documentation SHALL include a runbook, `doc/RUNBOOK.adoc`, with an ordered, followable procedure for each recurring or emergency operation: rotating the vault password, rotating a user or mail password, restoring a host from scratch, adding a host, renewing host SSH keys, rotating a TSIG secret, rolling a DNSSEC key, rotating DKIM keys and seeding the Bayes classifier.

#### Scenario: Rotating a TSIG secret under pressure
- **WHEN** an operator needs to rotate a zone's TSIG secret
- **THEN** the runbook gives the steps in order, including updating the secondaries' console and checking that transfers still succeed
