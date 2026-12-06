# Tasks

## 1. Check at the next image bump

- [ ] 1.1 Read the release notes and configuration reference of every `swissmakers/fail2ban-ui` release after v1.6.1 (starting with the pinned v1.6.2) for an option to target a specific config file, or a read-only mode
- [ ] 1.2 List any new UI feature that writes into `jail.local`
- [ ] 1.3 If neither option exists, record the version checked in this change and keep it open for the next bump

## 2. Adopt (only if upstream offers an option)

- [ ] 2.1 Set the option in `roles/fail2ban_ui/templates/compose.yml.j2`; write the `fail2ban-ui` (and if needed `fail2ban`) spec deltas
- [ ] 2.2 `invoke lint` and `invoke test-static`
- [ ] 2.3 Deploy to `testlab_vm`: change a Global Setting in the UI, then run `invoke check-drift` for the fail2ban role and confirm `jail.local` is untouched (or the UI refuses the edit)
- [ ] 2.4 Deploy to `production` and repeat the check on `carcosa`, then archive
