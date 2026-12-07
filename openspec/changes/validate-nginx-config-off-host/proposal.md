# Validate the rendered nginx configuration off the host

## Why

`roles/http` and `roles/cloud` both run `nginx -t` on the host, but nothing renders the complete nginx configuration and parses it before a deploy. `invoke test-static` renders every template, which catches Jinja errors, not nginx syntax or semantics; no molecule scenario covers `http`. A change to a vhost template is therefore only proven when the role runs against a host — in practice, the first run after touching one has to be watched.

## What Changes

- Add a test that assembles the whole `/etc/nginx` tree the roles would produce from `inventories/test` — `nginx.conf`, `conf.d/`, `conf-server/`, `sites-enabled/` for `http` and every application role that writes a vhost (`cloud`, `spam`, `mail`'s MTA-STS, `fail2ban_ui`, `monitoring`, `valheim`, `analytics`), plus `locations-enabled/nextcloud.conf` — and runs `nginx -t` against it in a disposable container.
- Provide the stubs nginx needs to load it: a self-signed certificate at `/etc/letsencrypt/live/<hostname_fqdn>/{fullchain,privkey,chain}.pem`, a small `dhparam.pem`, empty `.htpasswd` files, and resolvable upstream names.
- Run it in an Ubuntu image matching production's release, so the post-quantum `ssl_ecdh_curve` branch (OpenSSL 3.5+) is parsed by an nginx that knows the group, and the classical branch by an older one if both are kept.
- Fail the test as well on `conflicting server name` in nginx's output, which `nginx -t` reports only as a warning.
- Wire it into `invoke test` and CI next to the static tests.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. This is test infrastructure; the behaviour of the `http` role is unchanged.

## Impact

- `tests/` (a new playbook or script), `tasks.py` (a task or an extension of `test-static`), `.github/workflows/` (a job), and `doc/TESTING.adoc`.
- Needs Docker where it runs; CI's molecule jobs already have it, `test-static` does not.
- Limits that remain after this: header inheritance (a `location` with its own `add_header` silently dropping the security headers) is invisible to `nginx -t`, and so is a working-but-wrong vhost. Those still need a response check on a real host.
