# Re-check the fail2ban UI's config handling on its next upgrade

## Why

The fail2ban UI and `roles/fail2ban` both write `/etc/fail2ban/jail.local`, and the role wins: the UI's Global Settings (and, since v1.6.1, per-jail `ignoreip` entries) are written into that file and reverted by the next `playbooks/fail2ban.yml` run. The workarounds were weighed and rejected (see design.md, so the research is not repeated). What would settle it properly is an upstream option to make the UI write a specific file, or a genuine read-only mode, and either is the preferred outcome over any workaround.

## What Changes

A watch item, done at each image bump of `fail2ban_ui` (`tag` + `digest` in `roles/fail2ban_ui/defaults/main.yml` and `inventories/test/group_vars/all/fail2ban_ui.yml`):

- Read the upstream release notes and configuration reference of every version since the last check for an option that targets a specific config file, or a read-only mode. The last recorded check covered up to v1.6.1 (v1.5.4, v1.6.0 and v1.6.1 added neither); the pin is now v1.6.2, so start with v1.6.2's notes.
- Note any new UI feature that writes into `jail.local` (as per-jail `ignoreip` did in v1.6.1), since each is one more thing the role silently overwrites.
- If such an option exists: adopt it so the UI writes a file the role does not own, or runs read-only, and update the `fail2ban-ui` and `fail2ban` specs.
- If not: record the version checked and leave the change open for the next bump.

## Capabilities

### New Capabilities

None

### Modified Capabilities

None unless upstream adds the option; adopting it would modify `fail2ban-ui` (requirement "Read-plus-ban, not a configuration editor") and possibly `fail2ban` ("The role owns jail.local").

## Impact

- Only `roles/fail2ban_ui` (compose environment) and possibly `roles/fail2ban` if an option is adopted.
- Verified on `testlab_vm` (the UI's Docker-in-Docker needs a VM), then on `carcosa`: change a Global Setting in the UI, run `playbooks/fail2ban.yml` in check mode, and confirm whether `jail.local` drifts.
- No maintenance window; a UI recreate does not affect bans.
