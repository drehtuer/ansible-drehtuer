# Drop the Dovecot 2.3 template

## Why

`roles/imap` carries two configurations, `templates/dovecot-2.3.conf.j2` (Ubuntu 24.04) and `templates/dovecot-2.4.conf.j2` (26.04), chosen by `dovecot --version` in `tasks/main.yml` ("Read the installed dovecot version" and the `src:` expression of "Configure dovecot"). `carcosa` runs 26.04, so the 2.3 file exists only for hosts still on 24.04. Every change to the mail setup currently has to be made twice in two syntaxes.

## What Changes

- Delete `roles/imap/templates/dovecot-2.3.conf.j2` and render `dovecot-2.4.conf.j2` unconditionally.
- Keep reading `dovecot --version`, but turn it into an assertion (fail on anything below 2.4) instead of a template switch.
- **Move the comments first.** `dovecot-2.4.conf.j2` says the comments explaining *why* each setting is there live in the 2.3 file and are not repeated. Deleting the 2.3 file without carrying them over (the `auth_username_format` rationale, the sieve and imapsieve notes, the TLS notes) loses the only explanation of the configuration.
- Drop what only the 2.3 template reads: `imap.conf.ssl.ca` (rendered as 2.3's `ssl_ca`; 2.4 has no equivalent for serving) from `roles/imap/defaults/main.yml`, `meta/argument_specs.yml` and `inventories/test/group_vars/all/imap.yml`; and `domain_aliases` from the role's argument_specs, since only the 2.3 template names the served domains in a comment. Removing `imap.conf.ssl.ca` also removes the trap described in `evaluate-mail-client-certificates` (that path is Let's Encrypt's chain and must never become a client-validation CA).
- Update comments that refer to 2.3 (`dovecot-2.4.conf.j2` header, `tasks/main.yml`, the argument_specs `managesieve.max_scripts` text naming 2.3's `sieve_quota_max_scripts`).

## Capabilities

### New Capabilities

None

### Modified Capabilities

- `imap`: the version-selection requirement is replaced by a 2.4-only assertion, and the requirements that name 2.3 settings lose them.

## Impact

- **Ordering: only after the lab and molecule images have moved to 26.04**: `move-testlab-vms-to-ubuntu-2604` (`vm.sh`'s `LAB_VM_RELEASE` default), `move-molecule-images-to-ubuntu-2604` (`geerlingguy/docker-ubuntu2404-ansible`) and `move-nyarlathotep-to-ubuntu-2604`. The lab guests are 24.04 hosts too, and after this change the `imap` role fails on them.
- **`hastur` is kept one release behind on purpose**, for the `upgrade` role. Once this lands, a full-stack 24.04 -> 26.04 rehearsal on `hastur` can no longer deploy `imap` before the upgrade; the version switch is what made that rehearsal (and a real release upgrade, where the package and the release disagree for a while) work. Confirm nobody needs another 24.04 -> 26.04 rehearsal before merging; the next LTS upgrade will need a two-template period again if Dovecot's syntax changes.
- `tests/static.yml` renders every `*.j2` under `roles/`, so the 2.3 render simply disappears; the post-quantum checks there already name only the 2.4 file.
- The post-quantum key-exchange detection (`imap_tls_hybrid_kem`) belongs to the `post-quantum-key-exchange` capability and is out of scope here, even though on 26.04-only hosts it is always true.
- Verified on `testlab_vm` (26.04) and then `carcosa`: `invoke check-drift` for `imap` reports no change to `/etc/dovecot/dovecot.conf`. No maintenance window: the rendered 2.4 file must be byte-identical apart from comments.
