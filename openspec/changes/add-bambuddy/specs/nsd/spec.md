## MODIFIED Requirements

### Requirement: Both zones offer the same names
Each zone in `nsd.zones` SHALL carry apex A and AAAA records for this host and the subdomains served for every domain (`www`, `cloud`, `mail`, `spam`, `status`, `f2b`, `valheim`, `weblog`, `mta-sts`, `git`, `artifacts`, `bambuddy`). `mail` SHALL be an A/AAAA pair, never a CNAME, because it is the MX target; the others SHALL be CNAMEs to the apex. Names served over WireGuard only (`git`, `artifacts`, `bambuddy`) are published too: certbot validates them over the public address.

#### Scenario: Adding a served subdomain
- **WHEN** a new subdomain is served for every domain
- **THEN** it is added to both zones, with both zones' serials raised
