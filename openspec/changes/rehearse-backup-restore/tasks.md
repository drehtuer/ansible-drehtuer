# Tasks

## 1. Prepare

- [ ] 1.1 Deploy the full stack and `playbooks/backup.yml` to a pristine `yuggoth`, put recognisable data in place (a mailbox with messages, a Nextcloud user with files and a calendar, a Forgejo repository; the DKIM keys come from the role), and let `backup.service` take a snapshot.
- [ ] 1.2 Record checksums of that data, copy the restic repository off the guest, then boot a second pristine `yuggoth` from a disk of its own.

## 2. Restore in the order of proposal.md

- [ ] 2.1 Provision at the commit recorded in the deploy stamp, in `lab.sh`'s `PLAYBOOKS` order, pausing before `http`, `cloud`, `spam` and `forgejo`.
- [ ] 2.2 Install restic, open the copied repository, and restore `/home` after `playbooks/users.yml`.
- [ ] 2.3 Restore `/etc/letsencrypt/` before `playbooks/http.yml`; confirm certbot did not run.
- [ ] 2.4 Restore the globals, the `nextcloud` dump, `config` and `data` before `playbooks/cloud.yml`; confirm the role did not run `maintenance:install`.
- [ ] 2.5 Restore the DKIM keys before `playbooks/spam.yml`; confirm `_rspamd:_rspamd 0600` and that the role did not generate new keys.
- [ ] 2.6 Restore Forgejo's dump and `/var/lib/forgejo` before `playbooks/forgejo.yml`; run `forgejo doctor`.
- [ ] 2.7 Retrain RSpamd with `rspamd-train-bulk` once.
- [ ] 2.8 Run `playbooks/backup.yml` over the restored repository; confirm the old snapshots are still there and a new backup succeeds.

## 3. Verify

- [ ] 3.1 Nextcloud answers at `cloud.<domain>`, the user logs in and sees the files and the calendar, and `instanceid` in `config.php` is the original one.
- [ ] 3.2 Dovecot serves the restored mailbox over IMAPS with every message, and clients do not re-download (uidlist intact).
- [ ] 3.3 Outbound mail is DKIM-signed with the restored key (verified against that key's public half; the lab publishes no DNS records).
- [ ] 3.4 The Forgejo repository can be cloned and has the same head commit.
- [ ] 3.5 Update `doc/BACKUP.adoc` with corrections and timings, and drop its "no restore has ever been performed" caveat.
- [ ] 3.6 Run `invoke lint`.
