# Design: publishing the DS records

## Context

`roles/nsd` signs both zones with one KSK and one ZSK each (ECDSAP256SHA256), serves `<zone>.zone.signed`, re-signs weekly with 30-day signatures, and fails a run when the served signatures have fewer than `nsd.dnssec.min_signature_days` left. The KSKs are vaulted in `roles/nsd/files/dnssec/`, so a rebuilt host keeps them. No parent carries a DS yet.

## Goals / Non-Goals

**Goals:**
- Both zones validate as secure from any validating resolver.
- No window in which either zone is bogus.

**Non-Goals:**
- DANE (`restore-dane-tlsa-records`), which waits for this.
- Automating DS publication (CDS/CDNSKEY needs registrar support that is not available).

## Decisions

- **Publish only after the DNSKEY is served everywhere.** The DS must match a DNSKEY that this host and every secondary already serve, checked immediately before submission.
- **Recompute the DS from what is served, rather than trusting the stored values alone.** Pipe the served DNSKEY set into `dnssec-dsfromkey -2` and compare against the two records in the proposal; a mismatch means the served KSK is not the one the DS was computed for, and publishing would make the zone bogus.
- **One zone at a time.** Publish and verify `drehtuer.net`, then `drehtuer.de`, so a mistake affects one domain.

## Risks / Trade-offs

- [DS does not match the served KSK] → zone bogus for every validating resolver → mitigated by the recompute-and-compare step; recovery is removing the DS at the registrar, but resolvers keep the cached DS until its TTL in the parent runs out, so the outage outlasts the fix. This is why the step cannot be undone quickly.
- [Re-signing stops] → signatures expire about a month later and the zone turns bogus → the per-run expiry check in `roles/nsd` fails loudly well before that, provided the playbook keeps being run.
- [KSK lost, e.g. a rebuild without the vaulted keys] → a new DS has to be published and propagate, during which the zone is bogus → keys are vaulted in the repository and the generator never replaces an existing key.

## Migration Plan

1. Pre-checks (tasks section 1).
2. Publish `drehtuer.net`, verify; publish `drehtuer.de`, verify.
3. Rollback, if a zone turns bogus: remove that zone's DS at the registrar and wait out the parent's DS TTL.
