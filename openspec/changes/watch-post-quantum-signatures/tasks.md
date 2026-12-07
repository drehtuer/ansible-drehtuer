# Tasks

## 1. Watch

- [ ] 1.1 Check whether Let's Encrypt issues ML-DSA (or hybrid) certificates and certbot supports the key type.
- [ ] 1.2 Check whether the OpenSSH in the current Ubuntu LTS has a post-quantum signature key type for host and user keys.
- [ ] 1.3 Check whether a post-quantum DKIM algorithm has been standardised and is supported by RSpamd and the large receivers.
- [ ] 1.4 Check whether a post-quantum DNSSEC algorithm is registered and supported by `ldns`/NSD and validating resolvers.

## 2. Act

- [ ] 2.1 For each item that has become deployable, open a separate change against the owning role and drop it from this change's list.
- [ ] 2.2 Archive this change once all four items have moved to their own changes.
