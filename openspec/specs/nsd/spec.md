# nsd Specification

## Purpose

Authoritative DNS for the zones this host owns (`drehtuer.net` and `drehtuer.de`), served by NSD as a hidden primary that feeds Hetzner's secondaries over TSIG-authenticated transfers, with DNSSEC signing done on this host.

## Requirements

### Requirement: Authoritative service on declared public addresses only
NSD SHALL bind exactly the addresses listed in `nsd.listen` and nothing else. Loopback belongs to the `dns` role's unbound, so NSD SHALL NOT bind it, and the two services SHALL never share an address. `nsd.listen` MUST NOT be empty, since NSD with no `ip-address` binds every interface.

#### Scenario: Coexisting with the local resolver
- **GIVEN** unbound is bound to `127.0.0.1` and `::1`
- **WHEN** nsd starts on a host whose `nsd.listen` names its public IPv4 and IPv6 addresses
- **THEN** nsd answers on those public addresses only
- **AND** unbound keeps answering on loopback

### Requirement: Address families follow the listed addresses
The role SHALL enable `do-ip4` only when an IPv4 address is listed in `nsd.listen` and `do-ip6` only when an IPv6 address is listed, because `do-ip6: yes` without an IPv6 address makes NSD bind the IPv6 wildcard.

#### Scenario: Host that lists only IPv4
- **GIVEN** `nsd.listen` holds a single IPv4 address
- **WHEN** the role renders `nsd.conf`
- **THEN** it sets `do-ip6: no`
- **AND** nsd does not try to bind `::@53`, which would collide with unbound on `::1` and stop nsd from starting

### Requirement: Fail loudly when an address is missing
The role SHALL NOT bind the wildcard address and SHALL NOT use NSD's `ip-transparent`. An address that never arrives MUST leave nsd as a failed unit, which monitoring alerts on, rather than a running server that answers nobody.

#### Scenario: Listed address never appears
- **WHEN** one of the addresses in `nsd.listen` is not configured on the host
- **THEN** nsd fails to start and its unit is reported as failed

### Requirement: Start only after the network is online, and tolerate a late address
The role SHALL install the drop-in `/etc/systemd/system/nsd.service.d/10-boot-order.conf` with `Wants=` and `After=network-online.target`, `RestartSec=` from `nsd.systemd.restart_sec` (default 5 s) and a start limit of `nsd.systemd.start_limit_burst` attempts in `nsd.systemd.start_limit_interval_sec` (default 12 in 300 s), about a minute of tolerance, so that a reboot cannot leave the hidden primary dead.

#### Scenario: Reboot where an address is configured late
- **GIVEN** the host reboots and an address (for example IPv6 after duplicate address detection) appears after `network-online.target`
- **WHEN** nsd's first bind fails
- **THEN** systemd retries every 5 seconds for up to a minute
- **AND** nsd comes up once the address exists without anyone starting it by hand

#### Scenario: Checking the drop-in on a running host
- **WHEN** an operator runs `systemctl show nsd -p After -p RestartUSec -p StartLimitBurst`
- **THEN** the output shows `network-online.target` in `After` and the configured restart values, which `nsd.conf` does not show

### Requirement: Never an open resolver
The host SHALL use NSD, which contains no recursion code, for authoritative service. A query for a name outside the configured zones MUST be answered `REFUSED` without the recursion-available flag. Response rate limiting SHALL be enabled (`nsd.rrl`) against reflection abuse. The server SHALL hide its version and identity.

#### Scenario: Query for a foreign name on the public address
- **WHEN** an outside client asks the public address for a name outside `nsd.zones`
- **THEN** the answer is `REFUSED`
- **AND** the `ra` flag is not set

### Requirement: Local-only remote control
`nsd-control` SHALL be reachable only through the unix socket `/run/nsd/nsd.sock` and SHALL NOT listen on the default TCP port 8952.

#### Scenario: Network port scan
- **WHEN** the host's ports are listed
- **THEN** no TCP port 8952 is open, and `nsd-control` works locally through the socket

### Requirement: Hidden primary feeding Hetzner's secondaries
Each zone's NS records SHALL name Hetzner's secondaries (`ns1.first-ns.de.`, `robotns2.second-ns.de.`, `robotns3.second-ns.com.`), which pull the zone from this host. The world SHALL query them, not this host, so an outage here stops updates propagating rather than taking a zone down.

#### Scenario: This host is down
- **WHEN** nsd on this host is unavailable
- **THEN** the secondaries keep answering for the zones from their own copies until the SOA expire time
- **AND** no zone change reaches them until nsd is back

### Requirement: Zone transfers restricted to the secondaries and TSIG
`provide-xfr` SHALL list exactly the addresses in `nsd.secondaries` (Hetzner's three servers, both families) and require the zone's TSIG key from each; everyone else SHALL be refused by NSD's default deny. The configuration SHALL NOT contain a catch-all `provide-xfr: 0.0.0.0/0 BLOCKED`, because BLOCKED supersedes the other entries and would refuse the listed secondaries too.

#### Scenario: Transfer from an unlisted address
- **WHEN** an address not in `nsd.secondaries` requests AXFR
- **THEN** the transfer is refused

#### Scenario: Transfer from a secondary with the right key
- **WHEN** a listed secondary requests AXFR signed with the zone's TSIG key
- **THEN** the transfer succeeds over TCP

### Requirement: NOTIFY over IPv4 only
The role SHALL send a NOTIFY, signed with the zone's TSIG key, to each address in `nsd.notify` when a zone changes. For Hetzner that list SHALL hold the IPv4 addresses of the same three secondaries only, because Hetzner refuses a NOTIFY from this host's IPv6 address whatever key signs it; adding IPv6 back is the whole change if Hetzner ever accepts it.

#### Scenario: Zone change
- **WHEN** a zone is reloaded with a new serial
- **THEN** each of the three secondaries receives a NOTIFY on its IPv4 address and transfers promptly instead of waiting out the SOA refresh

### Requirement: One TSIG key per zone, named the way the secondary derives it
Each entry of `nsd.zones` SHALL carry its own `tsig` key with `name`, `algorithm` and `secret`. The name MUST be `<zone>.<primary-ip>.` exactly, since Hetzner derives it and offers no choice, and the algorithm SHALL be `hmac-sha256`. All keys SHALL be rendered into `/etc/nsd/nsd.conf.d/tsig.conf`, deduplicated by name. An empty secret SHALL fall back to source-address-only transfers (`NOKEY`).

#### Scenario: Wrong key name
- **WHEN** a zone's `tsig.name` differs from the name the secondary presents
- **THEN** NSD answers BADKEY, no transfer succeeds, and once the secondaries pass the SOA expire time the domain stops resolving
- **AND** the name actually presented can be read from `journalctl -u nsd | grep tsig`

#### Scenario: Static test of the rendered keys
- **WHEN** the static tests render `tsig.conf` for the test inventory
- **THEN** the number of distinct key names equals the number of zones

### Requirement: Transfer secrets never reach output
The TSIG secrets SHALL live only in `tsig.conf`, mode 0640 `root:nsd`, written by a task with `no_log`, so a `--diff` of `nsd.conf` from the drift check does not print them. No task SHALL loop over the zone dicts themselves; tasks SHALL loop over `nsd.zones | map(attribute='name')` and look the zone up, because Ansible prints the whole `item` of a failing loop.

#### Scenario: A looped zone task fails
- **WHEN** any per-zone task of the role fails
- **THEN** the failure output names the zone and contains no TSIG secret

### Requirement: TSIG rotation is a two-ended change
Rotating a zone's TSIG secret SHALL change the inventory value and the secondary operator's console entry for that zone alone, and SHALL be verified by forcing a serial increase and watching the transfer, since changing `tsig.conf` alone does not move the serial.

#### Scenario: Secret changed on one side only
- **WHEN** the secret is changed here but not in Hetzner's console
- **THEN** the secondaries keep serving their old copy and nothing propagates
- **AND** Hetzner answers a NOTIFY signed with the unknown key with `SERVER NOT AUTHORITATIVE FOR ZONE`, which identifies the zone whose secret did not take

### Requirement: Serve a zone before a secondary is pointed at it
A zone SHALL be deployed and answering on this host (`playbooks/nsd.yml`) before a secondary's console is switched to pull it from here. Switching first leaves the zone existing nowhere: the secondary drops its own copy, this host answers `REFUSED`, and every nameserver returns SERVFAIL.

#### Scenario: Taking over a zone's primary
- **WHEN** a new zone is added to `nsd.zones`
- **THEN** the playbook is run and the zone answers here first
- **AND** only then is the secondary's console changed to transfer from this host

### Requirement: Zone list is declared, not derived
`nsd.zones` SHALL be written out per host and SHALL NOT be derived from `domain`/`domain_aliases`. Those say which domains the host serves; `nsd.zones` says which zones it is authoritative for, and each zone needs hand-written records, its own serial and its own transfer key. With no zones declared the role SHALL configure nothing zone-specific.

#### Scenario: Domain served but DNS hosted elsewhere
- **WHEN** a domain is in `domain_aliases` but not in `nsd.zones`
- **THEN** the host serves the domain over HTTP and mail while NSD carries no zone for it

### Requirement: Configuration and zones are validated
The role SHALL run `nsd-checkconf` on `nsd.conf` and `nsd-checkzone` on every generated zone file on each run, so that a configuration nsd would not load fails the run instead of leaving the old one silently in place.

#### Scenario: Syntax error in a record
- **WHEN** a zone's records render into an unparseable zone file
- **THEN** the run fails at the validation task

### Requirement: Serial must rise when a zone changes
`nsd.zones[].serial` SHALL be raised by hand, per zone, whenever that zone's records change. For unsigned zones the role SHALL read the serial being served before writing anything and fail if a changed zone did not bring a higher one. The read SHALL run under `--check`, so `invoke check-drift` catches a forgotten bump. A first deployment or new zone SHALL be skipped, not failed.

#### Scenario: Record edited without a serial bump
- **GIVEN** DNSSEC is disabled
- **WHEN** a zone's records change but its serial does not
- **THEN** the run fails naming the zone and asking for a higher serial

### Requirement: Every delegated nameserver catches up
After applying zone changes (handlers flushed first), the role SHALL query every nameserver in each zone's own NS records and fail unless each serves the serial this host serves, retrying `nsd.propagation.retries` times `nsd.propagation.delay` seconds apart (default 10 × 6 s). The check SHALL be read-only and run under `--check`.

#### Scenario: Refused transfer
- **WHEN** a secondary never transfers the new serial (rejected key, missed NOTIFY, refused transfer)
- **THEN** the run fails after about a minute, naming the zone and the stale nameserver

#### Scenario: Negative cache after adding a record
- **WHEN** every nameserver answers a newly added name correctly but one resolver still returns NXDOMAIN
- **THEN** the zone is considered correct, since a resolver may serve a cached or NSEC-synthesised denial for up to the SOA minimum (3600 s)

### Requirement: Zones are DNSSEC-signed on this host
With `nsd.dnssec.enabled`, the role SHALL deploy `/usr/local/bin/nsd-sign-zone`, which signs `<zone>.zone` with `dnssec-signzone` using NSEC (not NSEC3) and the zone's keys, verifies the signatures (`-a`), checks the result with `nsd-checkzone` and moves it atomically to `<zone>.zone.signed`, which nsd serves. A zone SHALL be signed before `nsd.conf` names its signed file.

#### Scenario: Zone source changes
- **WHEN** a zone file changes, or no signed copy exists yet
- **THEN** the role signs that zone and reloads it
- **AND** an unchanged zone with a signed copy is not re-signed by the role

### Requirement: Signing keys are vaulted and survive a rebuild
Each zone SHALL have one KSK and one ZSK, ECDSAP256SHA256 (algorithm 13), generated by `roles/nsd/scripts/generate_dnssec_keys.sh` and stored vault-encrypted in `roles/nsd/files/dnssec/`. The role SHALL deploy only the keys of the zones the host serves, to `nsd.dnssec.key_dir`. Re-running the generator MUST NOT replace an existing key.

#### Scenario: Generator run again in a fresh checkout
- **WHEN** the generator runs for a zone that has encrypted keys, while the gitignored plaintext directory is empty
- **THEN** it stops without creating or changing a key
- **AND** only `--new ksk` or `--new zsk` adds one key of that kind, leaving the existing ones in place

#### Scenario: Host rebuilt from scratch
- **WHEN** the role runs on a new host
- **THEN** it deploys the same KSK, so the DS in the parent still matches and the zone does not turn bogus

#### Scenario: Rolling the ZSK
- **WHEN** a zone's ZSK is replaced
- **THEN** no registrar change is needed, since the DS covers the KSK only

### Requirement: The signer owns the served serial
`nsd-sign-zone` SHALL compute the served serial itself as today's `YYYYMMDD00` when that is ahead of the serial in effect, otherwise the serial in effect plus one, and sign with `-N keep`. It SHALL NOT rely on `dnssec-signzone -N increment|date|unixtime`, all of which derive the serial from the unchanged source and so do not rise on re-signing. `nsd.zones[].serial` is then the serial of the unsigned source only.

#### Scenario: Re-signing an unchanged zone twice in one day
- **WHEN** the signer runs repeatedly on the same source
- **THEN** each run serves a strictly higher serial and the secondaries transfer the fresh signatures

### Requirement: Weekly re-signing by a persistent systemd timer
The role SHALL install `nsd-resign.service` (oneshot, one `ExecStart` per zone, failing if any zone fails) and `nsd-resign.timer` (`nsd.dnssec.resign.on_calendar`, default Sundays 04:20, `Persistent=true`), against signatures valid `nsd.dnssec.signature_validity` (30 days). It SHALL remove the superseded `/etc/cron.d/nsd-resign`. The signer SHALL print nothing unless run from a terminal.

#### Scenario: Host down at the scheduled time
- **WHEN** the host is rebooting or off when the timer is due
- **THEN** the timer runs on the next boot instead of skipping the week

#### Scenario: Re-signing fails
- **WHEN** signing a zone fails under the timer
- **THEN** the unit fails, which is the only mail the timer produces

### Requirement: Served signatures are checked for expiry
On every run with DNSSEC enabled, the role SHALL read the RRSIG expiry of each zone's SOA as served and fail if fewer than `nsd.dnssec.min_signature_days` (default 7) remain, so a re-signing that is scheduled but not working is caught before the zone turns bogus.

#### Scenario: Timer silently stopped
- **WHEN** re-signing has not happened for more than three weeks
- **THEN** the next run of the role fails and reports the remaining days

### Requirement: Signing leaves nothing behind
`nsd-sign-zone` SHALL keep its cleanup trap armed to the end and sign inside a private working directory, so no temporary zone copy or `dsset-<zone>.` file is left anywhere. Any cleanup of leftover `<zone>.zone.??????` temporaries SHALL exclude `<zone>.zone.signed`, which the same pattern matches and which is the file nsd serves.

#### Scenario: Cleaning leftovers
- **WHEN** the role removes old signing temporaries from `/etc/nsd/zones`
- **THEN** both `.zone.signed` files are still present afterwards

### Requirement: A DS is published only after the zone serves its DNSKEY
The role SHALL NOT publish or require a DS record; that is a manual registrar step. A DS MUST be published only after this host and all secondaries serve the signed zone with the matching DNSKEY. A DS pointing at a key nobody serves makes the zone bogus, refusing mail and web together under `p=reject` DMARC.

#### Scenario: Signed zone without a DS in the parent
- **WHEN** a zone is signed but its parent carries no DS
- **THEN** validating resolvers treat it as unsigned and signature expiry has no effect on resolution

### Requirement: Both zones offer the same names
Each zone in `nsd.zones` SHALL carry apex A and AAAA records for this host and the subdomains the host serves for every domain (`www`, `cloud`, `mail`, `spam`, `status`, `f2b`, `valheim`, `weblog`, `mta-sts`, `git`). `mail` SHALL be an A/AAAA pair, never a CNAME, because it is the MX target; the others SHALL be CNAMEs to the apex. A name served over WireGuard only, such as `git`, is still published, because certbot validates it over the public address.

#### Scenario: Adding a served subdomain
- **WHEN** a new subdomain is served for every domain
- **THEN** it is added to both zones, with both zones' serials raised

### Requirement: Mail policy records
Each zone SHALL publish an MX to its own `mail.<zone>`, SPF `v=spf1 ip4:<v4> ip6:<v6> -all` at the apex and at `mail` (the HELO identity), DMARC `p=reject` with `adkim=s; aspf=s` at `_dmarc`, the MTA-STS `_mta-sts` TXT carrying the policy id, and the DKIM selector records the `spam` capability signs with. The zones SHALL NOT publish a TLS-RPT `_smtp._tls` record: its daily per-domain reports were noise once they had shown the enforced MTA-STS policy working.

#### Scenario: Host addresses change
- **WHEN** the host's IPv4 or IPv6 address changes
- **THEN** the A/AAAA records and both SPF records in each zone change with it, with the zone serials raised

### Requirement: Certificate issuance restricted by CAA
Each zone SHALL publish CAA records allowing only `letsencrypt.org` to issue, forbidding wildcard issuance (`issuewild ""`) and naming an `iodef` contact address in the zone.

#### Scenario: Another CA asked to issue
- **WHEN** a CA other than Let's Encrypt is asked for a certificate for a name in the zone
- **THEN** the CAA records forbid it

### Requirement: VPN endpoint name in both address families
The primary zone SHALL publish `vpn.<domain>` with both an A and an AAAA record for this host, so WireGuard peers configured with that name pick the family their network has.

#### Scenario: Peer on an IPv6-only network
- **WHEN** a peer on an IPv6-only mobile network resolves `vpn.<domain>`
- **THEN** it gets an AAAA record and reaches the tunnel over IPv6
