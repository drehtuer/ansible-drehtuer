# Tasks

## 1. Give the RSpamd UI its own policy

- [ ] 1.1 In `roles/spam/templates/nginx/spam.conf.j2`, stop including `conf-server/security.conf` and reproduce its complete header set (X-Content-Type-Options, Referrer-Policy, Permissions-Policy, HSTS with the exact shared value) and its dot-file deny, with a CSP that keeps `'unsafe-inline'` for script and style — following `roles/analytics/templates/nginx/analytics.conf.j2`.

## 2. Tighten the shared policy

- [ ] 2.1 Remove `'unsafe-inline'` from `script-src` and `style-src` in `roles/http/files/security.conf`, and update its comment.
- [ ] 2.2 Run `invoke lint` and `invoke test-static`.

## 3. Verify in a browser

- [ ] 3.1 Deploy `playbooks/http.yml` and `playbooks/spam.yml` to the lab; open the RSpamd UI at `spam.<domain>` in a browser, log in, and confirm it renders and works with no CSP violations in the console.
- [ ] 3.2 Open each other vhost that includes the shared file (static site, `f2b.<domain>`, the Valheim web map, `mta-sts.<domain>/.well-known/mta-sts.txt`) and confirm no CSP violations; give any that breaks its own policy the same way and repeat.
- [ ] 3.3 Confirm with `curl -sI` that each vhost sends exactly one `Content-Security-Policy` header and the expected HSTS value.
- [ ] 3.4 Deploy to `carcosa` and repeat 3.1-3.3 there.
