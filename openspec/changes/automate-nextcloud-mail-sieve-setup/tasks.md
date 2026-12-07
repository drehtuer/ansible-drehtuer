# Tasks

## 1. Watch upstream

- [ ] 1.1 Check nextcloud/mail#10356 and the `occ mail:*` command list of each new Mail release for a supported way to set `sieveEnabled`, `sieveHost`, `sievePort` and the STARTTLS mode on an account (or to apply a provisioning config from the CLI)
- [ ] 1.2 Decide whether the role should apply it to existing accounts, to new ones only, or through a provisioning config, and record the decision in this change

## 2. Implement (once 1.1 finds an API)

- [ ] 2.1 Add the Sieve setup to `roles/cloud`, guarded on the Mail app being installed and read-before-write so a converged host reports no change
- [ ] 2.2 Add a `cloud` spec delta for the new behaviour
- [ ] 2.3 Run `invoke lint`

## 3. Verify

- [ ] 3.1 On a lab guest with `allow_local_remote_servers` temporarily on, confirm a Mail account gets Sieve enabled by the role and its *Filters* screen saves a rule over ManageSieve
- [ ] 3.2 Deploy to `carcosa`, confirm a user's Filters screen works without manual Sieve settings, and that a second run reports no change
