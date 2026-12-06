# Confirm Spamhaus DQS fires on real mail

## Why

Spamhaus DQS is deployed on `carcosa`: the keyed `rbl.conf`/`rbl_group.conf` pass `rspamadm configtest`, `rspamadm configdump rbl` shows no public `spamhaus.org` zone left, the key answers Spamhaus's test queries (`2.0.0.127.<key>.zen.dq.spamhaus.net`, `dbltest.com.<key>.dbl.dq.spamhaus.net`), and a message from a home connection scored cleanly. No real message has yet been seen carrying one of these symbols. A replay of old mail cannot prove ZRD, because a domain in old mail is no longer fresh.

## What Changes

- Watch new mail for the DQS symbols in `X-Spamd-Result`: `SPAMHAUS_ZEN`, `RBL_DBL_*`, `DBL_*`, `ZRD_VERY_FRESH_DOMAIN`/`ZRD_FRESH_DOMAIN`, `RBL_ZRD_*`, `SH_EMAIL_DBL*`, `SH_EMAIL_ZRD_*`, `SH_AUTHBL_RECEIVED`, `URIBL_SBL*`, `SPAMHAUS_SBL_URL`.
- Judge ZRD from new mail in `TrainSpam` (missed spam), where it is meant to help.
- Watch `SH_EMAIL_DBL_ABUSED` in particular: at 7.0 it files a message on its own, and it fires on a *legitimate* domain that was abused, so it is the likeliest false positive. If it misfiles real mail, lower its weight in `roles/spam/files/rspamd/rbl_group.conf`.
- Note when reading scores: `DBL_SPAM` scores RSpamd's own 6.5, not the 7 in `rbl_group.conf`, whose value does not take effect for that symbol.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. Verification of the existing `spam` requirement "Spamhaus DQS only with a key".

## Impact

- No code change unless `SH_EMAIL_DBL_ABUSED` or another weight needs adjusting, which would be its own small edit to `rbl_group.conf`.
