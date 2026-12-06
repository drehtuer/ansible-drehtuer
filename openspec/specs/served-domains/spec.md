# served-domains Specification

## Purpose

Defines which domains the host serves and how that one list drives the certificate, the web vhosts, Nextcloud and mail, so that adding or removing a domain is a single inventory edit.

## Requirements

### Requirement: One list of served domains
The set of domains a host serves SHALL be defined once, by the host's `domain` (primary) and `domain_aliases` (secondaries) in the inventory. Every role that needs the list SHALL derive it as `[domain] + domain_aliases` rather than keep its own copy; `http.domains` is defined as exactly that expression.

#### Scenario: Production domains
- **GIVEN** `carcosa` with `domain: drehtuer.net` and `domain_aliases: [drehtuer.de]`
- **WHEN** any role builds its list of served domains
- **THEN** the list is `drehtuer.net`, `drehtuer.de`, in that order

#### Scenario: Lab domains
- **GIVEN** the `testlab` group, whose `domain`/`domain_aliases` live in `group_vars/testlab/identity.yml`
- **WHEN** a test host is configured
- **THEN** it serves `lab.lan` and `lab.test`, names that resolve nowhere and for which no public certificate can be issued

### Requirement: Adding a domain is one edit
Adding a domain to `domain_aliases` SHALL extend, without any further edit, the certificate, every static vhost, the `cloud` and `spam` vhosts, Nextcloud's `trusted_domains`, Postfix's mailbox domains, virtual aliases and sender-login map, and RSpamd's DKIM signing and key generation.

#### Scenario: A third domain is added
- **WHEN** a domain is appended to `domain_aliases` and the playbooks are run
- **THEN** the certificate covers the new domain and each of its subdomains
- **AND** Postfix accepts mail for the mailboxes under it and RSpamd signs mail from it

### Requirement: Every served domain is a full domain
Each served domain SHALL carry the same subdomains, the same certificate, the same vhosts and the same mailboxes; a secondary domain SHALL NOT be a redirect or alias of the primary.

#### Scenario: Same subdomain on both domains
- **WHEN** a client requests `cloud.drehtuer.de` or `cloud.drehtuer.net`
- **THEN** both are answered by the same Nextcloud vhost under the same certificate

### Requirement: Certificate name set
The single certificate SHALL cover the host FQDN, each served domain, and every entry of `http.letsencrypt.subdomains` under every served domain, as a sorted, deduplicated set.

#### Scenario: Names on the production certificate
- **GIVEN** subdomains `cloud`, `f2b`, `mail`, `mta-sts`, `spam`, `status`, `valheim`, `weblog`, `www`
- **WHEN** the `http` role computes the certificate names
- **THEN** the set is `carcosa.drehtuer.net`, both domains, and each subdomain under both domains

### Requirement: Every certificate name resolves before it is requested
Every name in `http.letsencrypt.subdomains` SHALL resolve to the host, for every served domain, before the `http` role runs with it, because certbot validates each name over HTTP-01 and one failing challenge fails the whole certificate, including the renewal of names that already worked.

#### Scenario: A subdomain is added
- **WHEN** a new subdomain is to be added to `http.letsencrypt.subdomains`
- **THEN** its records are first published in `nsd.zones` for every served domain and confirmed to resolve publicly
- **AND** only then is the name added and `playbooks/http.yml` run

#### Scenario: A name does not resolve
- **WHEN** the `http` role requests a certificate including a name that does not resolve to the host
- **THEN** certbot fails the whole request and no name on the certificate is renewed

### Requirement: Both zones authored in the repository
The DNS zones of every served domain SHALL be authored in the repository, in `nsd.zones`, each served from this host as a hidden primary with its own TSIG transfer key.

#### Scenario: Zone source
- **WHEN** a record for `drehtuer.net` or `drehtuer.de` has to change
- **THEN** the change is made in `nsd.zones` and deployed with `playbooks/nsd.yml`, not in a registrar or secondary console
