## ADDED Requirements

### Requirement: The Watchdog reaches an off-host dead man's switch
Where `monitoring_watchdog_ping_url` is set, Alertmanager SHALL also deliver the `Watchdog` to that URL every `watchdog_ping_interval` (5m), in addition to the daily mail and never as resolved, so that a stopped host or monitoring pipeline is reported by a service that depends on neither this host nor its Postfix.

#### Scenario: Host powered off
- **WHEN** the host stops sending Watchdog pings for longer than the receiver's grace period
- **THEN** the off-host service notifies the administrator through a channel this host does not deliver

#### Scenario: Every interval pings
- **WHEN** the host is healthy
- **THEN** one ping leaves per `watchdog_ping_interval`, with none skipped

#### Scenario: Testlab host
- **WHEN** the role runs on a testlab host
- **THEN** `alertmanager.yml` has no webhook receiver, the URL file is absent, and no ping is sent to the production check

### Requirement: The ping URL is treated as a credential
`monitoring_watchdog_ping_url` SHALL be vault-encrypted, set for production only, and written to a file only root and Alertmanager's group can read, never into `alertmanager.yml`, which is world-readable.

#### Scenario: Unprivileged user on the host
- **WHEN** a user outside the `prometheus` group reads `alertmanager.yml`
- **THEN** it names the URL file and not the URL, and the file itself is refused

## MODIFIED Requirements

### Requirement: An always-firing Watchdog proves the pipeline works
A `Watchdog` alert (`vector(1)`, severity `watchdog`) SHALL fire permanently and be routed to its own receiver with `group_wait` 0s, `group_interval` 5m and a `repeat_interval` of `watchdog_interval` (24h), never sending a resolved mail, so that a day without a Watchdog mail means scraping, rule evaluation, routing or SMTP has stopped.

#### Scenario: Healthy host
- **WHEN** nothing is wrong
- **THEN** `Watchdog` is the only firing alert and one Watchdog mail arrives per day

#### Scenario: Alertmanager is restarted or reloaded
- **WHEN** Alertmanager restarts or reloads between two Watchdog mails
- **THEN** no extra mail is sent, and the next one still arrives 24h after the last, give or take `group_interval`

#### Scenario: What it cannot cover
- **WHEN** the host is powered off or off the network
- **THEN** no mail is sent at all, and only the off-host dead man's switch reports it
