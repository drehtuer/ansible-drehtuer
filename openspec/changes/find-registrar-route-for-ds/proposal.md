# Find a registrar route for publishing the DS records

## Why

Both zones are DNSSEC-signed, but validation only starts once each parent (`net`, `de`) carries a DS record for the zone's KSK, and only the registrar can put it there. Hetzner, the current registrar, offers no route at all, so `publish-dnssec-ds-records` and, behind it, `restore-dane-tlsa-records` are blocked until a route exists.

What has already been established from Hetzner's own documentation, so it does not need researching again:

- Robot Webservice API: "Domain registration is not available via the Robot Webservice".
- Domain Registration Robot (mail interface): its complete documented field list is `user, job, task, domain, holder, adminc, techc, zonec, generalc, abusec, ns1..ns5, disconnect, authcode` - nothing for DNSSEC, DS, key tag, algorithm or digest.
- DNS Console: its `DS` record type is for delegating a signed *child* zone from a zone hosted there, not for getting a DS into `de` or `net`.
- CDS/CDNSKEY automation (RFC 7344) is out as well: it needs a registrar that scans for those records.

So there is no self-service route: not UI, API or mail.

## What Changes

- Ask Hetzner support once, in one ticket, whether staff can submit a DS for `drehtuer.net` and `drehtuer.de` to the registries (over EPP). Documentation describes the self-service surface, not what staff can do.
- If they cannot, choose a registrar that accepts DS submissions for both `.net` and `.de` and transfer both domains to it. This is less disruptive than it sounds: the registrar does not host the DNS, so `carcosa` stays the hidden primary and Hetzner's secondaries and the delegation (NS records) stay as they are.
- Record the decision and the resulting route (ticket answer, or new registrar and how it takes a DS) so `publish-dnssec-ds-records` can be carried out.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This is a decision and an administrative step at the registrar; no host behavior changes.

## Impact

- No code. Registrar account for both domains; possibly a domain transfer (auth codes from Hetzner's Domain Registration Robot).
- Unblocks `publish-dnssec-ds-records`, which in turn unblocks `restore-dane-tlsa-records`.
- Risk of a transfer: the delegation must survive it unchanged. A registrar that resets NS records on transfer would point the domains away from Hetzner's secondaries.
