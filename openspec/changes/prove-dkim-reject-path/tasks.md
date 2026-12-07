# Tasks

## 1. Produce the evidence

- [ ] 1.1 Optionally lengthen RSpamd's log retention on `carcosa` beyond four daily generations, or plan to capture within a day
- [ ] 1.2 From an outside host, send a message with an invalid DKIM signature (signed, then body altered) to a served address
- [ ] 1.3 Capture RSpamd's log line showing `R_DKIM_REJECT` with action `reject`, and Postfix's `milter-reject` line with "DKIM signature present but invalid"

## 2. Close

- [ ] 2.1 Confirm the sender received a rejection at SMTP time and no copy was delivered
- [ ] 2.2 Archive this change; if the reject did not fire, fix `force_actions.conf` first
