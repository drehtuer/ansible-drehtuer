# spam Specification

## Purpose

RSpamd as the spam filter and DKIM signer for all mail through Postfix: how inbound mail is scored, flagged and in two narrow cases refused, how outbound mail is signed and its keys rotated, and the tools and web UI that train and inspect the filter.

## Requirements

### Requirement: RSpamd uses the shared Redis and the local resolver
The role SHALL install RSpamd, point its Redis backend at `database.redis.ip4`:`database.redis.port`, and point RSpamd's own DNS resolution at `127.0.0.1` (the caching resolver of the `dns` role) rather than `/etc/resolv.conf`, so DNS-based checks query a resolver this host controls.

#### Scenario: DNS-based check
- **WHEN** RSpamd looks up SPF, DKIM, DMARC or a blocklist zone
- **THEN** the query goes to the resolver on `127.0.0.1`

### Requirement: Spam is delivered and flagged, never rejected by score
`actions.conf` SHALL set `reject = null`, `add_header = 6` and `greylist = 4`, so a message is never refused because of its score; spam is delivered with a verdict header and filed by the delivery-time sieve of the `imap` role, keeping a false positive recoverable by the user.

#### Scenario: High-scoring message
- **WHEN** a message scores far above 6
- **THEN** it is accepted and delivered with `X-Spam: Yes`, not rejected

### Requirement: Verdict headers on every message
RSpamd SHALL add `X-Spam: Yes` to every message at or above the `add_header` threshold (replacing any such header already present), plus `X-Spamd-Result` listing every symbol that fired, `X-Spam-Level`, `X-Spam-Status` and `Authentication-Results`, including for mail from local and authenticated senders (`skip_local = false`, `skip_authenticated = false`).

#### Scenario: Inbound spam
- **WHEN** a message reaches the `add_header` threshold
- **THEN** the delivered copy carries `X-Spam: Yes` and an `X-Spamd-Result` with every symbol and its score

#### Scenario: Forged header from outside
- **WHEN** a message arrives already carrying `X-Spam: Yes` and scores below the threshold
- **THEN** the delivered copy does not carry that header

### Requirement: Forged mail is refused on SPF fail or broken DKIM only
`force_actions.conf` SHALL reject a message regardless of score when `R_SPF_FAIL` (the sender domain's `-all` policy does not authorise the sending host) or `R_DKIM_REJECT` (a DKIM signature is present and does not verify) fires. Softer results (`R_SPF_NA`, `R_DKIM_NA`, `R_SPF_SOFTFAIL`, `R_SPF_NEUTRAL`, temporary or DNS failures) SHALL NOT cause a rejection.

#### Scenario: SPF fail below the spam threshold
- **WHEN** a message carrying `R_SPF_FAIL` scores 3.8 against a required 6
- **THEN** it is rejected with "sender domain SPF policy does not authorise this host"

#### Scenario: Invalid DKIM signature
- **WHEN** a message carries a DKIM signature that does not verify
- **THEN** it is rejected with "DKIM signature present but invalid"

#### Scenario: Sender with no policy
- **WHEN** a message comes from a domain publishing neither SPF nor DKIM
- **THEN** it is scored normally and not rejected

### Requirement: GTUBE variants exist for every action
RSpamd SHALL set `gtube_patterns = "all"`, enabling the GTUBE test strings for every action and not only the one that rejects (the `add_header` variant begins with `Y` instead of `X`), so the spam-flagging path can be tested end to end.

#### Scenario: Testing the flagging path
- **WHEN** a message containing the `add_header` GTUBE variant is sent to a served address
- **THEN** it is delivered with `X-Spam: Yes`

### Requirement: A confident Bayes verdict flags on its own
The weight of `BAYES_SPAM` SHALL be greater than the `add_header` threshold (7.0 against 6), so a classifier at full confidence can flag a message unaided while a lukewarm one cannot. The threshold SHALL NOT be lowered instead, because that moves the bar under legitimate mail, which never carries `BAYES_SPAM`.

#### Scenario: Snowshoe spam with valid authentication
- **WHEN** a message passes SPF, DKIM and DMARC, is on no list, and Bayes is certain it is spam
- **THEN** its score reaches the `add_header` threshold

### Requirement: Local sender patterns are scored, not decisive
RSpamd SHALL score the header `From:` against two regular-expression maps under `/etc/rspamd/local.d/maps.d/`: `LOCAL_SENDER_DOMAIN_SUSPECT` (a `.shop` domain) and `LOCAL_SENDER_LOCALPART_SUSPECT` (a small vocabulary followed by four or more digits), at 3.0 each, so neither alone nor both together reach `add_header`. Map changes SHALL be picked up by RSpamd's map watcher without a reload.

#### Scenario: One pattern matches
- **WHEN** a message from `info75620@example.org` has no other spam indicators
- **THEN** it scores 3.0 from the map and is not flagged

#### Scenario: Map edited
- **WHEN** a map file changes during a run
- **THEN** RSpamd is not reloaded or restarted for it

### Requirement: Local fuzzy storage learns from hand-filed spam
The role SHALL enable RSpamd's `worker "fuzzy"` (`count = 1`) with Redis as its store, leaving its bind socket at RSpamd's default `localhost:11335`, and add a writable fuzzy_check rule `local` on `127.0.0.1:<spam.fuzzy_port>` (algorithm `mumhash`, flag `spam.fuzzy_flag`) beside the read-only public rule. A hit scores `LOCAL_FUZZY_DENIED` at 12.0.

#### Scenario: Message filed into TrainSpam
- **WHEN** a user moves a message into `TrainSpam`
- **THEN** the `imap` role's learn script posts its body hash to `/fuzzyadd` under `spam.fuzzy_flag`
- **AND** a later message with the same body scores `LOCAL_FUZZY_DENIED`, whatever its sender domain

#### Scenario: Flag shared with the imap role
- **WHEN** `spam.fuzzy_flag` or `spam.fuzzy_port` is changed
- **THEN** the fuzzy_check rule and the `imap` learn scripts use the new value together, because it is one shared variable

### Requirement: Spamhaus DQS only with a key
When `spam_dqs_key` is non-empty the role SHALL deploy `local.d/rbl.conf` (keyed Spamhaus DQS zones: ZEN, DBL, AuthBL, ZRD, SBL; no HBL) and `rbl_group.conf`. `rbl.conf` SHALL be `0640 root:_rspamd`, rendered with `no_log`, with the key trimmed of whitespace. With an empty key both files SHALL be removed. The key SHALL be set for production only.

#### Scenario: Production
- **GIVEN** `spam_dqs_key` is set in `group_vars/production`
- **WHEN** the role runs, including in `check-drift` with `--diff`
- **THEN** RSpamd queries the keyed `dq.spamhaus.net` zones and the key appears in no output or log

#### Scenario: Lab host
- **GIVEN** `spam_dqs_key` is empty
- **WHEN** the role runs
- **THEN** `rbl.conf` and `rbl_group.conf` are absent and RSpamd uses its packaged rules and the public zones

#### Scenario: Key vaulted with a trailing newline
- **WHEN** the vaulted key ends in a newline
- **THEN** the rendered `rbl.conf` still parses

### Requirement: Configuration is tested before it is applied
The role SHALL run `rspamadm configtest` after rendering every RSpamd file and before its handlers run, and fail the run if it fails, because a reload reports success with an unparseable configuration and RSpamd then fails at the next cold start.

#### Scenario: Broken configuration
- **WHEN** a rendered file is not valid UCL
- **THEN** the run fails and RSpamd is neither reloaded nor restarted

### Requirement: Controller requires its password from every client
The controller SHALL listen on `127.0.0.1:<spam.http_port>` only, configured in `override.d/worker-controller.inc` (`0640 root:_rspamd`) with `secure_ip = []` and `password`/`enable_password` set to `spam.controller_password`, so requests proxied from 127.0.0.1 are not trusted without the password. Any old `local.d/worker-controller.inc` SHALL be removed.

#### Scenario: Unauthenticated local learn request
- **WHEN** a POST to `/learnspam` arrives on the controller from 127.0.0.1 without the password
- **THEN** it is refused

### Requirement: Web UI behind basic auth at spam.<domain>
The role SHALL serve the controller UI through nginx at `spam.<domain>` for every domain in `http.domains`, over HTTPS on IPv4 and IPv6, behind HTTP basic auth from the vault-encrypted `spam.htpasswd` (deployed `0640 root:www-data`). The vhost SHALL NOT include files no role creates.

#### Scenario: No credentials
- **WHEN** `https://spam.drehtuer.net/` is requested without credentials
- **THEN** nginx answers 401

### Requirement: DKIM keys are generated per domain and selector, never replaced
The role SHALL deploy `/usr/local/bin/dkim_keygen.sh` and run it on every run to create `/var/lib/rspamd/dkim/<domain>.<selector>.key` (with the DNS record beside it as `.txt`) for every served domain and every entry of `spam.dkim.selectors`, each with its own type (`rsa` with `bits`, or `ed25519`). An existing key SHALL never be regenerated or deleted. Keys SHALL be `0600` in a `0700` directory owned by `_rspamd`.

#### Scenario: Re-run with all keys present
- **WHEN** the role runs and every key already exists
- **THEN** no key is touched and the task reports unchanged

#### Scenario: New selector added
- **WHEN** a selector is added to `spam.dkim.selectors`
- **THEN** a key and record are generated for it for every served domain and the task reports changed

### Requirement: The signing list is checked against the key list
The role SHALL fail before generating keys unless `spam.dkim.sign` is non-empty, every selector in it is listed in `spam.dkim.selectors`, and every `rsa` entry in `spam.dkim.selectors` has `bits`.

#### Scenario: Signing with an unknown selector
- **WHEN** `spam.dkim.sign` names a selector missing from `spam.dkim.selectors`
- **THEN** the run fails with a message naming the rule

### Requirement: Outbound mail is signed for every served domain
`dkim_signing.conf` SHALL have one block per served domain, generated from `[domain] + domain_aliases` and the generator's path pattern, signing locally originated and authenticated mail with every selector in `spam.dkim.sign`, one `DKIM-Signature` each. It SHALL set `allow_username_mismatch = true` (logins are bare names), keep `allow_hdrfrom_mismatch` false, and set `allow_missing_key = false`.

#### Scenario: Mail submitted on port 587
- **WHEN** an authenticated user submits mail from either served domain
- **THEN** the message leaves with one valid signature per selector in `spam.dkim.sign` for that domain

#### Scenario: Subdomain sender
- **WHEN** a message is sent from a subdomain of a served domain
- **THEN** it is signed as the parent domain

#### Scenario: Foreign domain
- **WHEN** a message has a `From:` domain this host holds no key for
- **THEN** it is not signed

### Requirement: An RSA signature always accompanies Ed25519
Outbound mail SHALL always carry an RSA signature verifiable by every receiver; an Ed25519 selector SHALL only be signed with alongside an RSA one, because major receivers do not verify Ed25519 and treat it as no key. Production signs with `s202612r` (RSA-4096) and `s202612e` (Ed25519).

#### Scenario: Receiver without Ed25519 support
- **WHEN** a receiver that does not implement Ed25519 verifies a message from this host
- **THEN** the RSA signature verifies and DMARC passes on it

### Requirement: DKIM rotation is generate, publish, then sign
A rotation SHALL use new selector names, never a new key under a published selector, in three steps: add the keys to `spam.dkim.selectors` and run the role; publish their records in `nsd.zones` beside the old ones and verify that resolvers serve them matching the keys; only then move `spam.dkim.sign`. Superseded records and selectors SHALL stay published until mail signed with them is no longer in flight.

#### Scenario: Generate step
- **WHEN** new selectors are added to `spam.dkim.selectors` while `sign` is unchanged
- **THEN** keys are created and outbound mail is still signed with the old selectors only

#### Scenario: Verify before switching
- **WHEN** the new records are published
- **THEN** each served `p=`, joined from its quoted strings, matches the public key derived from the private key RSpamd signs with, before `sign` is changed

### Requirement: Bulk training tool accounts for every message
The role SHALL deploy `/usr/local/bin/rspamd-train-bulk <spam|ham> <path>...` (`0750`, it embeds the controller password) and never run it. It SHALL accept directories, mbox files and single messages, skip messages under 256 bytes, check the controller before sending, and report every message as learned, skipped, failed or unaccounted.

#### Scenario: Exit status
- **WHEN** a run finishes
- **THEN** it exits 0 if every message was accounted for, 3 if some failed or were unaccounted (listed in the report), 1 if nothing reached the classifier, and 2 on usage errors

#### Scenario: Report file
- **WHEN** a run finishes
- **THEN** a `status<TAB>path<TAB>message` report is written to `/var/tmp/rspamd-train-bulk-<class>-<stamp>.txt` unless `TRAIN_BULK_REPORT` names another path

#### Scenario: Batch size and timeout
- **WHEN** no overrides are given
- **THEN** messages are sent 20 per `rspamc` call with a 60-second timeout, overridable by `TRAIN_BULK_BATCH` and `TRAIN_BULK_TIMEOUT`

### Requirement: A corpus is never re-sent to recover a shortfall
Operators SHALL NOT re-send a corpus the classifier has already seen to chase unaccounted messages, because RSpamd's learn cache is written after the tokens and a re-run learns part of it twice. The role SHALL NOT reset, re-seed or otherwise modify the classifier state in Redis; the existing spam-side skew of the classifier is accepted.

#### Scenario: Shortfall in a run
- **WHEN** a training run reports unaccounted messages
- **THEN** any re-send is a deliberate decision made against the listed files, not a re-run of the corpus

#### Scenario: Role deployment
- **WHEN** the spam role runs
- **THEN** the classifier's learn counters are unchanged
