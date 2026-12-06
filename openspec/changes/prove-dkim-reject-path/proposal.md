# Prove the DKIM reject path on real mail

## Why

`roles/spam/files/rspamd/force_actions.conf` rejects on `R_SPF_FAIL` and on `R_DKIM_REJECT` regardless of score. The SPF half has been seen rejecting real inbound mail, including a message scoring 3.80 against a required 6.00, which only the forced action could have refused. `R_DKIM_REJECT` has never appeared on a real message, only in RSpamd's startup lines registering the symbol, so that half is unexercised.

## What Changes

- Capture one real (or deliberately constructed) inbound message that carries `R_DKIM_REJECT` and was refused: RSpamd's log line with the symbol and action `reject`, and Postfix's `milter-reject` with "DKIM signature present but invalid".
- The quickest proof is constructed: from an outside host, send to a served address a message with a DKIM signature that no longer verifies (sign it, then alter the body), from a domain whose key is published.
- The evidence is perishable: RSpamd's log rotates daily keeping four generations, so capture the lines when they appear, or lengthen the retention first. An empty log is not proof that nothing was rejected.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. Verification of the existing `spam` requirement "Forged mail is refused on SPF fail or broken DKIM only".

## Impact

- No code change expected. If the DKIM reject turns out not to fire, fix `force_actions.conf` in this change and add a delta then.
