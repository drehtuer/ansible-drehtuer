## ADDED Requirements

### Requirement: The Watchdog reaches an off-host dead man's switch
Where an off-host check is configured, Alertmanager SHALL also deliver the `Watchdog` to that receiver on a fixed interval, so that a host that is off, offline, or whose monitoring pipeline has stopped is reported by a service that does not depend on this host or its Postfix. The ping URL SHALL be vault-encrypted and set for production only.

#### Scenario: Host powered off
- **WHEN** the host stops sending Watchdog pings for longer than the receiver's grace period
- **THEN** the off-host service notifies the administrator through a channel this host does not deliver

#### Scenario: Testlab host
- **WHEN** the role runs on a testlab host
- **THEN** no ping is sent to the production check
