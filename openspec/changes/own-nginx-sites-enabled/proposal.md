# Make the http role own the whole of sites-enabled

## Why

`roles/http` renders and enables the vhosts in `http.sites`, but nothing deletes a site that has left the list: the old `sites-available/<name>.conf` and its `sites-enabled` link stay on disk and keep being served. That is how one name ends up claimed by two vhosts. nginx resolves it by keeping whichever loaded first and logs a `conflicting server name` warning, while `nginx -t` still reports success — so neither the role nor `invoke check-drift` notices. It happened when `roles/monitoring` took `status.<domain>` over from a static placeholder; that role now deletes `sites-{available,enabled}/status.conf` itself, which fixes the instance and not the class.

## What Changes

- The http role compares the `*.conf` entries in `/etc/nginx/sites-enabled/` against the full set of vhosts that should exist — its own (`http_to_https.conf`, `default_server.conf`, one per `http.sites` entry) plus those of the application roles — and removes every other enabled vhost and its `sites-available` file.
- Introduce a way for the application roles to declare their vhosts so the http role knows the full set. Today they write their files directly: `cloud` (`cloud.conf`, plus `locations-*/nextcloud.conf`), `spam` (`spam.conf`), `mail` (`mta-sts.conf`), `fail2ban_ui`, `monitoring`, `valheim` and `analytics` (each `<role>.conf` plus a `.htpasswd` beside it). The declaration mechanism is the open design question, see `design.md`.
- Fail the run when `nginx -T` reports `conflicting server name`, so a duplicate claim is caught even where pruning does not reach.
- Once in place, drop the special-case removal of `status.conf` from `roles/monitoring`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `http`: the role removes vhosts nobody declares and fails on conflicting server names.

## Impact

- `roles/http` (tasks, defaults, `meta/argument_specs.yml`), and every inventory copy of `http.yml` if the declaration lives there.
- The application roles listed above (other capabilities): each declares its vhost.
- Ordering risk: if pruning runs in `playbooks/http.yml` before the application roles have ever declared themselves, a naive implementation deletes their live vhosts. The set must be complete before pruning is switched on, or pruning must only remove what the http role itself once created.
- `.htpasswd` files in `sites-enabled` are not vhosts (`include sites-enabled/*.conf` does not load them) and must not be pruned as such.
