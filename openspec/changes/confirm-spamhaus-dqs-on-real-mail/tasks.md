# Tasks

## 1. Watch

- [ ] 1.1 Over a few weeks, grep `X-Spamd-Result` of new mail in `Spam` and `TrainSpam` on `carcosa` for the DQS symbols listed in the proposal
- [ ] 1.2 Record at least one real message where a DQS symbol fired, and whether a ZRD symbol fired on spam that landed in `TrainSpam`
- [ ] 1.3 Check legitimate mail (INBOX) for any DQS symbol, `SH_EMAIL_DBL_ABUSED` above all

## 2. Act on the result

- [ ] 2.1 If `SH_EMAIL_DBL_ABUSED` (or another DQS symbol) misfiled legitimate mail, lower its weight in `roles/spam/files/rspamd/rbl_group.conf`, deploy, and confirm with `rspamadm configdump`
- [ ] 2.2 Archive once a DQS symbol has been seen on real spam and none has misfiled legitimate mail
