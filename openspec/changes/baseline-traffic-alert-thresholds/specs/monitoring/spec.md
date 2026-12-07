## MODIFIED Requirements

### Requirement: Traffic alerts are scoped to the WAN interface
`HostEgressHigh` and `HostIngressHigh` SHALL compare the 15-minute rate on the interface named by `monitoring.alerts.network.interface`, which defaults to `ansible_facts['default_ipv4'].interface` with no fallback, against `egress_mbit` and `ingress_mbit`. Those thresholds SHALL be set from the host's measured traffic baseline with headroom above its ordinary peaks, and kept identical in the role defaults and `inventories/group_vars/all/monitoring.yml`.

#### Scenario: Interface fact
- **WHEN** the playbook runs
- **THEN** facts are gathered and the rendered rule names the default route's interface

#### Scenario: Sustained egress
- **WHEN** the WAN interface sends more than `egress_mbit` averaged over 15 minutes for 5 minutes
- **THEN** `HostEgressHigh` fires as a warning

#### Scenario: Ordinary peak
- **WHEN** a nightly backup or a Nextcloud sync burst produces the host's usual peak traffic
- **THEN** neither traffic alert fires
