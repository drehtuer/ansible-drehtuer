# Rehearse the backup restore end to end

## Why

The backup/restore procedure in `doc/BACKUP.adoc` ("Restore order") has never been followed end to end. Single files have been restored and compared on `carcosa`, and the dumps checked for completeness, but no restore has produced a working host. The restore order is the part most likely to cost time under pressure, and three of its steps are traps rather than sequence: `roles/http`, `roles/spam` and `roles/cloud` each generate a missing artefact and report success, so restoring `/etc/letsencrypt`, the DKIM keys or Nextcloud's `config.php` after the role has run is too late. Until a restore into the lab yields a Nextcloud that answers and a mailbox Dovecot serves, the backup is a plan.

## What Changes

- Follow `doc/BACKUP.adoc`'s restore order on a pristine lab guest (`yuggoth`, reset with `vm.sh reset`), restoring from a repository written by `roles/backup` on the lab:
  1. Provision from this repository at the commit recorded by the deploy stamp (`/var/lib/ansible/deployed/`), running the playbooks in the order `.claude/skills/testlab/lab.sh` carries in `PLAYBOOKS`.
  2. Restore `/etc/letsencrypt/` before `playbooks/http.yml` — otherwise certbot issues a new certificate (rate limits, and only once DNS points at the new host). On the lab, the certificate is seeded by `lab.sh seed-certs` instead; note what differs.
  3. Restore `/var/lib/rspamd/dkim` before `playbooks/spam.yml` — the role's key generation skips an existing key and creates a missing one, silently rotating keys under a published selector. Check owner `_rspamd:_rspamd` and mode `0600`, which RSpamd requires.
  4. Restore `/var/www/nextcloud/config/config.php` before `playbooks/cloud.yml` — the role runs `occ maintenance:install` when it is missing, giving a fresh instance whose `instanceid` and `secret` do not match the restored database.
  5. Restore the databases (the dumps are `mariadb-dump --databases`, so importing one runs `USE <db>` and overwrites that database), then Nextcloud's data directory, then `occ` repair as needed.
  6. Retrain RSpamd from the restored mail with `rspamd-train-bulk`, once.
  7. DNS last (not applicable on the lab).
- Correct `doc/BACKUP.adoc` wherever the rehearsal shows the written order or commands to be wrong, and record the time each step took.
- Record the result as the backup capability's restore evidence.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This verifies documented behaviour; it changes no role.

## Impact

- `doc/BACKUP.adoc` (restore order, commands, timings).
- Possibly `.claude/skills/testlab/` if the rehearsal is scripted there.
- The host prerequisites (base image, disk layout, bootstrap access) are undocumented and a restore runs into that gap; note what was needed.
- Use a restic at least as new as the one that wrote the repository.
