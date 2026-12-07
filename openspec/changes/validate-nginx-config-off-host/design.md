# Design: off-host nginx configuration check

## Context

The nginx configuration is spread over eight roles, uses absolute paths (`/etc/nginx/conf.d/*.conf`, `/etc/letsencrypt/live/<fqdn>/...`, `/run/php/php<version>-fpm.sock`), and depends on run-time facts (`http_php_version`, `http_tls_hybrid_kem`). The static tests already render every template against `inventories/test` with those facts supplied as variables, but write each to a scratch file rather than into a tree nginx could load. The Dev Container user has no general `sudo`, and CI has no vault password, so the check must work from `inventories/test` alone.

## Goals / Non-Goals

**Goals:**

- A template change that nginx would reject fails before deploy, locally and in CI.
- The check covers the application vhosts, not only `roles/http`'s own.

**Non-Goals:**

- Checking response behaviour (headers, redirects, 404s) — that stays a host-level check.
- Replacing the on-host `nginx -t` in the roles.

## Decisions

Open — choose one:

1. **Static render plus a container.** Extend the render step of `tests/static.yml` (or a sibling playbook) to write the nginx files at their real relative paths under a scratch root, then `docker run` an Ubuntu image of production's release with nginx installed, mount the tree at `/etc/nginx`, add the stubs, and run `nginx -t`. Covers every role's vhost in one pass; no Ansible run against a container.
2. **Molecule scenario for `http`.** Converge `roles/http` in a systemd container with a seeded self-signed certificate (as `lab.sh seed-certs` does, so the SAN comparison skips certbot); the role's own `nginx -t` is the check. Proves the real tasks, but only `http`'s files unless the application roles converge too, and those pull in Docker, MariaDB and Nextcloud.
3. **nginx in the build container.** Install nginx in the shared Dev Container image and run `nginx -t -p <scratch> -c <scratch>/nginx.conf`. No Docker needed, but the absolute paths in `nginx.conf` and the snippets would have to be rewritten for the test, which tests something other than what is deployed.

Option 1 is the likely choice; it matches how the static tests already work.

## Risks / Trade-offs

- The test image's nginx/OpenSSL can drift from production's → pin the image to production's release and let Renovate move it.
- Upstream names that do not resolve in the container make `nginx -t` fail → use `127.0.0.1` upstreams in `inventories/test`, or add `--add-host` entries.
- `nginx -t` passing is a necessary, not sufficient, condition → keep the watch-the-first-run guidance for header behaviour.
