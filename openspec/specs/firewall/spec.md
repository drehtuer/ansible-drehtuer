# firewall Specification

## Purpose

The host's packet filter: default-deny iptables/ip6tables rules rendered from one template for both families, a data-driven allow-list, Docker's forwarded traffic and the WireGuard tunnel's forwarding and NAT, all owned in one place and restored wholesale.

## Requirements

### Requirement: Default deny for both families
The role SHALL install `iptables` and `iptables-persistent`, render `/etc/iptables/rules.v4` and `rules.v6` (mode 0600) from one template, and enable `netfilter-persistent`. Both families SHALL drop INPUT and FORWARD by default and accept OUTPUT, accept established/related traffic and loopback, and drop invalid packets for every protocol.

#### Scenario: Unsolicited connection to a closed port
- **WHEN** a new TCP connection arrives for a port not in the allow-list
- **THEN** it is rejected with a TCP reset (UDP with port-unreachable, other protocols with a prohibition)

#### Scenario: Fix applied to one family
- **WHEN** a rule is changed in the template
- **THEN** both `rules.v4` and `rules.v6` change together

### Requirement: ICMP needed for IPv6 to work
The IPv6 rules SHALL accept packet-too-big, time-exceeded, parameter-problem, echo-request, router and neighbor solicitation/advertisement and redirect; the IPv4 rules SHALL accept new echo-requests.

#### Scenario: Path MTU discovery over IPv6
- **WHEN** a router sends packet-too-big to the host
- **THEN** the packet is accepted

### Requirement: Data-driven allow-list
New inbound connections SHALL be accepted only for the ports listed in `firewall.rules.tcp` and `firewall.rules.udp`, each with a comment. On the production inventory that is TCP 22, 25, 53, 80, 443, 587, 993 and UDP 53 and 51820. TCP 53 SHALL stay open alongside UDP 53, because zone transfers (AXFR) are TCP-only.

#### Scenario: Secondary pulls a zone
- **WHEN** one of Hetzner's secondaries opens TCP/53 to transfer a zone
- **THEN** the connection is accepted

### Requirement: Rate limiting declared on the rule
A rule marked `rate_limit: true` SHALL limit new connections per source to `firewall.rate_limit.hitcount` within `firewall.rate_limit.seconds` (10 in 10 s) and drop the excess, keyed to that rule's port so moving the service cannot leave the limiter on the old one. SSH (TCP 22) SHALL be rate-limited.

#### Scenario: SSH brute force
- **WHEN** one address opens more than 10 new SSH connections within 10 seconds
- **THEN** the excess connections are dropped

### Requirement: Rules validated before installation
Each rules file SHALL be checked with `iptables-restore --test` or `ip6tables-restore --test` before it replaces the installed one.

#### Scenario: Template renders an invalid rule
- **WHEN** a rendered rules file is rejected by the test restore
- **THEN** the task fails and the active rules are unchanged

### Requirement: Published container ports are filtered in DOCKER-USER
When `firewall.docker.enabled` is true the role SHALL manage `DOCKER-USER`: return established traffic, return only the ports in `firewall.docker.published` arriving on `firewall.docker.wan_interface`, and drop everything else from that interface. Published container ports SHALL be listed there only, never also in `firewall.rules`, since DNATed traffic traverses FORWARD and an INPUT rule admits none of it.

#### Scenario: Container published without being listed
- **WHEN** a container is started with `-p` for a port not in `firewall.docker.published`
- **THEN** connections to it from the internet are dropped

#### Scenario: Removing a container's port
- **WHEN** a container that had published ports is removed
- **THEN** its ports are removed from `firewall.docker.published` as well, so they cannot open for whatever publishes them next

### Requirement: Internet-facing interface is derived without fallback
`firewall.docker.wan_interface` and `firewall.wireguard.wan_interface` SHALL default to the interface of the IPv4 default route from gathered facts, with no fallback value, so a wrong guess fails templating instead of leaving the DROP matching nothing. `playbooks/firewall.yml` SHALL gather facts.

#### Scenario: Facts unavailable
- **WHEN** the default route's interface cannot be determined
- **THEN** the run fails rather than rendering rules for a guessed interface

### Requirement: Services that own chains are restarted after a restore
A rules change SHALL reload `netfilter-persistent` first, then restart Docker and fail2ban, each only when its service is installed, because restoring flushes their chains (and with the `nat` table, Docker's NAT chains). The role SHALL work on a host that runs neither.

#### Scenario: Rules changed on the Docker host
- **WHEN** the rules files change on a host running Docker and fail2ban
- **THEN** Docker and fail2ban are restarted after the reload and recreate their chains
- **AND** a published container's TCP listener may refuse connections until the container reports healthy, which is not a firewall fault

### Requirement: VPN forwarding and NAT when the host terminates the tunnel
With `firewall.wireguard.enabled`, the role SHALL accept FORWARD traffic in on the tunnel interface and only established/related traffic out to it, emit a `nat` table that masquerades the peer ranges (IPv4 and the IPv6 ULA) out of the WAN interface, and redirect udp/`redirect_port` (443) to `listen_port` (51820) in PREROUTING. Disabled, no VPN rule and no `nat` table SHALL be emitted.

#### Scenario: Connection from the internet to a peer
- **WHEN** a host on the internet tries to open a connection to a peer's tunnel address
- **THEN** it is not forwarded

#### Scenario: Network that only allows 443
- **WHEN** a peer sends its handshake to udp/443
- **THEN** it is redirected to the tunnel's port and the tunnel comes up, with no INPUT rule for udp/443 needed

### Requirement: The firewall owns the persistent rules
`/etc/iptables/rules.v4` and `rules.v6` SHALL be the only place host firewall rules are configured and are restored wholesale; other roles SHALL NOT add persistent rules of their own (for example `PostUp` lines in `wg0.conf`), which the next restore would flush.

#### Scenario: Firewall run after the tunnel is up
- **WHEN** the firewall role runs on a host with an active tunnel
- **THEN** every VPN rule is present afterwards, coming from the rules files
