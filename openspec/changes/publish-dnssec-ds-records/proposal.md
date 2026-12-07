# Publish the DS records, and only then is DNSSEC actually on

## Why

Both zones are signed on `carcosa` and the signed copies transfer to all three of Hetzner's secondaries, but neither parent carries a DS record, so every validating resolver still treats them as unsigned: answers come back without the AD flag. The signing so far is inert by design, which is what made it safe to deploy without a maintenance window. Publishing the DS for each zone's KSK is the step that turns validation on.

## What Changes

Give the registrar these DS records (digest type 2, SHA-256, of each zone's KSK; algorithm 13, ECDSAP256SHA256) and wait for them to appear in the parent:

```
drehtuer.net. IN DS 43736 13 2 A2063E2191F71BD3F561C1D21E525F5291BCE400C5776A2670C470B23A11E5DD
drehtuer.de.  IN DS 51108 13 2 8EB48A3A121749C1E543CE9DE7EB46B59B49A409387D265594BEC0EBD3A09FA0
```

Ordering, which is not interchangeable: the zone must already serve the matching DNSKEY (on this host and on all three secondaries) before the DS is published. A DS published first does not degrade the zone, it makes it *bogus*: validating resolvers refuse every answer, and with `p=reject` DMARC on both domains that is mail and web at once.

From the moment the DS exists, the weekly re-signing (`nsd-resign.timer`) becomes load-bearing: until then expired signatures go unnoticed; afterwards they take both domains off the internet. The role's check of the served RRSIG expiry against `nsd.dnssec.min_signature_days` is what catches a timer that quietly stopped, so `playbooks/nsd.yml` has to keep being run.

Blocked on `find-registrar-route-for-ds`: Hetzner offers no way to submit a DS.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `nsd`: adds the requirement that both parents carry the DS and the zones validate as secure.

## Impact

- Registrar action only; no code change. `roles/nsd` already signs, re-signs and checks expiry.
- From this change on, a lost KSK, a stopped re-signing timer or a wrong DNSKEY takes both domains down for validating resolvers, instead of being inert.
- `restore-dane-tlsa-records` becomes possible once this is verified.
