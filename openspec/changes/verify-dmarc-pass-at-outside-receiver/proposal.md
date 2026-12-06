# Read dmarc=pass from an outside receiver

## Why

Both DKIM signatures of both domains have been verified by independent implementations (dkimpy against live DNS, Thunderbird's DKIM check on submitted mail). What none of that shows is how a real receiving server evaluates SPF, DKIM and DMARC alignment together under this domain's `p=reject; adkim=s; aspf=s`, and which of the two signatures (`s202612r` RSA-4096, `s202612e` Ed25519) it actually checks. DMARC itself has not been seen evaluated by another server for either domain.

## What Changes

- Send one message from each served domain (`drehtuer.net`, `drehtuer.de`) through submission on port 587 to an outside receiver: a large mailbox provider (e.g. a Gmail address) and/or an authentication checker such as `check-auth@verifier.port25.com`, which mails back its evaluation.
- Read the `Authentication-Results` header of the received copy (or the checker's report): `spf=pass`, `dkim=pass` for each signature with its selector, and `dmarc=pass` aligned on the sending domain.
- No configuration change is expected. If anything fails, open a separate change for the fix.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This verifies existing `spam` (DKIM signing) and `mail` behavior from outside.

## Impact

- No code or inventory change. Uses the production host and one outside mailbox or checker address.
