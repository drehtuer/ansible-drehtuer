# Drop 'unsafe-inline' from the shared Content-Security-Policy

## Why

`roles/http/files/security.conf` scopes the CSP to this origin, but still allows `'unsafe-inline'` for both `script-src` and `style-src`, because the RSpamd web UI proxied at `spam.<domain>` includes the same file and needs inline script and style. Every other vhost that includes the shared file inherits that weakening, so an injected inline script on any of them would run.

## What Changes

- Give the vhosts that genuinely need inline script/style their own policy, and remove `'unsafe-inline'` from `script-src` and `style-src` in the shared `security.conf`.
- The worked pattern already exists twice: `roles/monitoring` (Grafana, adds `'unsafe-eval'` and `blob:`) and `roles/analytics` (GoAccess) do not include `conf-server/security.conf` at all and reproduce its full header set, dot-file deny included, with a widened CSP. Do the same in `roles/spam/templates/nginx/spam.conf.j2`.
- Two traps decide the shape:
  - nginx drops every inherited `add_header` as soon as a block declares one, so a per-location policy has to repeat the whole header set, HSTS included.
  - At one level nginx *accumulates* `add_header`: including the shared file and adding a second CSP sends two CSP headers, and a browser enforces both, so the widened one has no effect. A vhost with its own policy must not include `security.conf`.
- Check every other consumer of the shared file in a browser after the change, since any of them may rely on inline script or style too: the static sites (`site.conf.j2`), `roles/fail2ban_ui` (`f2b.<domain>`), `roles/valheim` (web map), `roles/mail` (`mta-sts.<domain>`). Any that breaks gets its own policy the same way. `roles/cloud` does not include the shared file (Nextcloud sends its own CSP).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `http`: the shared CSP no longer permits inline script or style.

## Impact

- `roles/http/files/security.conf`.
- `roles/spam/templates/nginx/spam.conf.j2` (another capability's role): its own complete header set with inline permitted, without including the shared file.
- Possibly `roles/fail2ban_ui`, `roles/valheim` and `roles/mail` vhosts, if the browser check shows they need inline.
- Verification needs a browser: a 200 from `curl` does not prove a UI still works under a stricter CSP; a blocked script returns 200 and renders an empty or broken page. Check the browser console for CSP violations on each vhost.
