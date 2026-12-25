## Context

The lab guest cannot obtain a Let's Encrypt certificate, so `lab.sh seed-certs` writes one into `/etc/letsencrypt/live/<fqdn>/` with exactly the SAN set the `http` role compares against, which makes the role skip certbot. Today that certificate is a self-signed leaf. The notify_push daemon (rustls/webpki) refuses a self-signed certificate even if trusted, because webpki rejects a certificate that is a CA (or self-issued) when presented as the end entity.

## Goals / Non-Goals

**Goals:**
- `occ notify_push:setup https://cloud.<lab domain>/push` passes on a lab guest, so `playbooks/cloud.yml` and `playbooks/site.yml` complete unattended.
- The `http` role's SAN comparison still finds the expected names and skips certbot.

**Non-Goals:**
- Weakening TLS verification in `roles/cloud` or the push daemon.
- Making the lab CA trusted anywhere but the guest.

## Decisions

- **Two-level PKI generated with openssl on the guest.** A CA key and certificate (`basicConstraints=critical,CA:TRUE`, `keyUsage=keyCertSign,cRLSign`), and a leaf (`basicConstraints=CA:FALSE`, `keyUsage=digitalSignature,keyEncipherment`, `extendedKeyUsage=serverAuth`, the SAN list). The leaf's issuer must differ from its subject; this is what rustls checks.
- **CA trusted through the distribution's store**: copy the CA certificate to `/usr/local/share/ca-certificates/lab-ca.crt` and run `update-ca-certificates`, so rustls (which notify_push builds with native or webpki roots, see below), curl and PHP all see it.
- **Keep the Let's Encrypt lineage layout** (`cert.pem`, `chain.pem`, `fullchain.pem`, `privkey.pem`), since `roles/http` and the mail roles read those paths.
- **Regenerate the CA per seeding** and delete its key once it has signed: the guest trusts this CA, so a kept key would be a credential to protect, and nothing needs it again.
- **`lab.sh verify` checks the chain and the name**, through `Verified peername` in the output of `openssl s_client`. The cipher line and `Verification: OK` both appear for connections that were not verified.

## Risks / Trade-offs

- notify_push may be built with bundled webpki roots rather than the system store. If so, the system CA is ignored; check the daemon's behaviour first, and if it uses bundled roots, pass the CA through the environment variable or option it offers for extra roots, if any, instead. → Verify before committing to the trust-store approach.
- A second `seed-certs` run must replace both CA and leaf consistently, or the trust store holds a stale CA. → Remove the previous `lab-ca.crt` and re-run `update-ca-certificates --fresh`.

## Open Questions

None. The notify_push binary uses the system trust store, so installing the CA there is sufficient.
