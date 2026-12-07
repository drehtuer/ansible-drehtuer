# Tasks

## 1. Decide

- [ ] 1.1 Choose the approach from `design.md` and record it there.

## 2. Build

- [ ] 2.1 Render the nginx files of `http`, `cloud`, `spam`, `mail`, `fail2ban_ui`, `monitoring`, `valheim` and `analytics` from `inventories/test` into a tree laid out as `/etc/nginx`.
- [ ] 2.2 Generate the stubs: self-signed certificate under `/etc/letsencrypt/live/<hostname_fqdn>/`, `dhparam.pem`, empty `.htpasswd` files.
- [ ] 2.3 Run `nginx -t` in a container of production's Ubuntu release; fail on a non-zero exit or on `conflicting server name` in the output.
- [ ] 2.4 Add an `invoke` task (or extend `test-static`/`test`) and a CI job; document it in `doc/TESTING.adoc`.
- [ ] 2.5 Run `invoke lint`.

## 3. Verify

- [ ] 3.1 The check passes on the current templates locally and in CI.
- [ ] 3.2 Introduce a deliberate syntax error in `roles/http/templates/site.conf.j2` and confirm the check fails; revert.
- [ ] 3.3 Introduce a duplicate `server_name` across two vhosts and confirm the check fails; revert.
