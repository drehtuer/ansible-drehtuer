# Design: http role owns sites-enabled

## Context

nginx loads `/etc/nginx/sites-enabled/*.conf` alphabetically. Three kinds of file land there: the http role's own (`http_to_https.conf`, `default_server.conf`, `http.sites`), application vhosts written by seven other roles, and `.htpasswd` files beside some of them. Every playbook is runnable on its own, so the http role cannot assume the application roles ran in the same play, and their role defaults are not visible to it.

## Goals / Non-Goals

**Goals:**

- A vhost that nobody declares any more disappears on the next `playbooks/http.yml` run.
- A name claimed by two vhosts fails a run instead of being a log warning.

**Non-Goals:**

- Moving the application vhost templates into the http role.
- Managing `locations-enabled` in the same step (only `cloud` uses it; can follow the same pattern later).

## Decisions

Open — choose one declaration mechanism:

1. **Inventory list.** `http.application_vhosts` lists the file names the application roles own (`cloud`, `spam`, `mta-sts`, `fail2ban_ui`, `monitoring`, `valheim`, `analytics`). Simple and visible; a second place to edit when a role adds a vhost, which the http role can enforce by failing when an application role's file is present but undeclared.
2. **Ownership marker.** Each vhost file starts with a fixed comment naming its owning role; the http role prunes files whose owner is `http` but are not in `http.sites`, and leaves other owners alone. Fixes the observed class (static sites dropped from `http.sites`) without a central list, but not an application role being removed.
3. **Drop-in manifest.** Each application role writes `/etc/nginx/vhosts.d/<role>` naming its file(s); the http role prunes enabled vhosts not in its own set or any manifest. Self-registering, but a removed role leaves its manifest unless it cleans up.

Independent of the choice: run `nginx -T` after enabling vhosts and fail when its output contains `conflicting server name`.

## Risks / Trade-offs

- Pruning with an incomplete set deletes a live vhost → introduce the declaration first, deploy and confirm it, and only then enable pruning; make the first pruning run a check-mode run on `carcosa`.
- `.htpasswd` and other non-`.conf` files must be left alone.
- The conflict check depends on nginx's warning text → keep it a simple substring match and cover it in a test.

## Migration Plan

1. Add the declaration mechanism and declare every existing application vhost.
2. Add the conflict check; deploy and confirm it passes on lab and `carcosa`.
3. Enable pruning; run `invoke check-drift --playbook=playbooks/http.yml` against `carcosa` and confirm it would remove nothing.
4. Remove the `status.conf` special case from `roles/monitoring`.

## Open Questions

- Which mechanism (1, 2 or 3).
