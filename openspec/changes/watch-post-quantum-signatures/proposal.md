# Watch for post-quantum signatures

## Why

Key exchange is post-quantum on every TLS service and on SSH (see `openspec/specs/post-quantum-key-exchange/spec.md`). Signatures are not, and none of them can be yet. A quantum computer could forge a signature once it exists, but could not go back and forge or decrypt anything already sent, so this is the less urgent half — and there is nothing deployable to move to. This change is the standing watch for when that changes.

## What Changes

Nothing until an option appears. The signatures in use, in order of how much they would matter:

- **TLS certificate** — ECDSA P-384 from Let's Encrypt (`roles/http/files/letsencrypt_cli.ini`: `key-type = ecdsa`, `elliptic-curve = secp384r1`). Public CAs do not issue ML-DSA certificates yet. When they do it is a `key-type` change, but at roughly 2.4 KB per signature and 1.3 KB per key a post-quantum chain adds 10 KB or more to every full handshake, likely past the first round trip.
- **SSH host keys and user keys** — Ed25519 and RSA (`roles/sshd/files/`, `sshd.host_keys`). The OpenSSH in Ubuntu 26.04 has no post-quantum signature type.
- **DKIM** — RSA-4096 (`s202612r`) plus Ed25519 (`s202612e`), both signing every message since the rotation away from RSA-2048 (`spam.dkim` in `inventories/group_vars/all/spam.yml`). That rotation is a hedge against classical attacks, not a post-quantum measure. No post-quantum DKIM algorithm is standardised.
- **DNSSEC**, once enabled — ECDSAP256SHA256. Nothing post-quantum is deployable, and its signature sizes would hit the UDP response size hardest.

When one of these gets a deployable post-quantum option, open a change for that item alone (it will touch the owning role: `http`, `sshd`, `spam` or `nsd`) and remove it from this list.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. A future move would modify `post-quantum-key-exchange` (whose last requirement scopes signatures out) and the owning role's spec.

## Impact

None now. Check points: Let's Encrypt announcements and certbot's supported `key-type`s; OpenSSH release notes for a post-quantum signature key type; IETF DKIM work on new algorithms; DNSSEC algorithm registrations.
