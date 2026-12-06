# Tasks

## 1. Prepare

- [ ] 1.1 Deploy the full stack to `yuggoth`, put recognisable data in place (a mailbox with messages, a Nextcloud user with files, a DKIM key), and let `backup.service` take a snapshot.
- [ ] 1.2 Copy the restic repository and its password off the guest, then reset `yuggoth` to a pristine image.

## 2. Restore in the documented order

- [ ] 2.1 Provision at the commit recorded in the deploy stamp, in `lab.sh`'s `PLAYBOOKS` order, pausing before `http`, `spam` and `cloud`.
- [ ] 2.2 Restore `/etc/letsencrypt/` before `playbooks/http.yml`.
- [ ] 2.3 Restore the DKIM keys before `playbooks/spam.yml`; confirm `_rspamd:_rspamd 0600` and that the role did not generate new keys.
- [ ] 2.4 Restore `config/config.php` before `playbooks/cloud.yml`; confirm the role did not run `maintenance:install`.
- [ ] 2.5 Import the database dumps, restore the Nextcloud data directory, run `occ` repair as needed.
- [ ] 2.6 Retrain RSpamd with `rspamd-train-bulk` once.

## 3. Verify

- [ ] 3.1 Nextcloud answers at `cloud.<domain>`, the user logs in and sees the files, and `occ status` reports the original `instanceid`.
- [ ] 3.2 Dovecot serves the restored mailbox over IMAPS with every message, and clients do not re-download (uidlist intact).
- [ ] 3.3 Outbound mail is DKIM-signed with the restored key (the published selector verifies).
- [ ] 3.4 Update `doc/BACKUP.adoc` with corrections and timings, and drop its "no restore has ever been performed" caveat.
