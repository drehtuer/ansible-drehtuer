# Rehearse the backup restore end to end

## Why

The backup/restore procedure in `doc/BACKUP.adoc` ("Restore order") has never been followed end to end. Single files have been restored and compared on `carcosa`, and the dumps checked for completeness, but no restore has produced a working host. The restore order is the part most likely to cost time under pressure, and three of its steps are traps rather than sequence: `roles/http`, `roles/spam` and `roles/cloud` each generate a missing artefact and report success, so restoring `/etc/letsencrypt`, the DKIM keys or Nextcloud's `config.php` after the role has run is too late. Until a restore into the lab yields a Nextcloud that answers and a mailbox Dovecot serves, the backup is a plan.

## What Changes

- Restore a repository written by `roles/backup` on one lab guest onto a second, pristine one. Both are `yuggoth`, each with its own disk (`LAB_VM_STATE`), so the first can still be compared with. The order to test, where it differs from `doc/BACKUP.adoc` today:
  1. Provision from this repository at the commit recorded by the deploy stamp (`/var/lib/ansible/deployed/`), in the order `.claude/skills/testlab/lab.sh` carries in `PLAYBOOKS`, pausing before `http`, `cloud`, `spam` and `forgejo`.
  2. Install restic by hand before the first restore. `playbooks/backup.yml` installs it, is not in `PLAYBOOKS`, and initialises an empty repository when it finds none, so the old repository has to be in place before it runs.
  3. Restore `/home` after `playbooks/users.yml`, so the accounts own it.
  4. Restore `/etc/letsencrypt/` before `playbooks/http.yml` - otherwise certbot issues a new certificate (rate limits, and only once DNS points at the new host). On the lab the certificate comes from a lab CA; note what differs.
  5. After `playbooks/database.yml` and before `playbooks/cloud.yml`: PostgreSQL's globals, then the `nextcloud` dump with `pg_restore --create`, then Nextcloud's `config` and `data`. `cloud.yml` creates an empty database if there is none, which `pg_restore --create` then refuses to replace, and it runs `occ`, which needs database, `config.php` and data directory together. With no `config.php` it installs a fresh instance whose `instanceid` and `secret` do not match the database.
  6. Restore `/var/lib/rspamd/dkim` before `playbooks/spam.yml` - the role's key generation skips an existing key and creates a missing one, silently rotating keys under a published selector. RSpamd requires owner `_rspamd:_rspamd` and mode `0600`; that account does not exist before the package is installed, and restic restores numeric ids.
  7. Restore Forgejo's dump, then `/var/lib/forgejo`, then run `playbooks/forgejo.yml` and `forgejo doctor`. The numeric-id question of step 6 applies to its `git` account too.
  8. Retrain RSpamd from the restored mail with `rspamd-train-bulk`, once.
  9. DNS last (not applicable on the lab).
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
