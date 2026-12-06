# Open the Valheim map in a browser

## Why

The WebMap at `valheim.<domain>` is an application that runs in the browser, and every mechanical check of it passes: 401 without credentials and 200 with on both domains, the page title is `Valheim WebMap`, `/api/status` reports the plugin with tiles rendering, a real PNG tile comes back, and `/ws` answers `101 Switching Protocols` over HTTP/1.1. None of that proves the page draws. The monitoring and analytics vhosts both shipped green with a page that rendered nothing, both times because of a `Content-Security-Policy` the page's own JavaScript could not live under. This vhost serves a three.js 3D view under the shared `conf-server/security.conf` policy: `script-src 'self' 'unsafe-inline'`, `img-src 'self' data:`, `connect-src 'self'`, no `'unsafe-eval'`, no `blob:`, no `worker-src`.

## What Changes

- Open `https://valheim.drehtuer.net/` (and `valheim.drehtuer.de`) in a desktop browser with the developer console open, log in, and confirm: the map draws, the 3D view renders, player positions and pins update live over the WebSocket, and the console shows no CSP violations.
- If the policy blocks anything, widen it for this vhost only, the way roles/analytics and roles/monitoring do: stop including `conf-server/security.conf` in `roles/valheim/templates/nginx/valheim.conf.j2`, declare its headers (and its dotfile deny) once at server level with only the needed source added, because nginx accumulates `add_header` and a browser enforces every policy it is given. Then the valheim spec's "Map vhost per served domain" requirement changes accordingly.

## Capabilities

### New Capabilities

None

### Modified Capabilities

None if the page renders under the shared policy. If a CSP widening is needed, `valheim` ("Map vhost per served domain") is modified in a follow-up delta.

## Impact

- Manual browser check; no code change unless the CSP blocks the page.
- Possibly `roles/valheim/templates/nginx/valheim.conf.j2`.
