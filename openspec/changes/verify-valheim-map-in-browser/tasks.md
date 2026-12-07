# Tasks

## 1. Browser check

- [ ] 1.1 Open `https://valheim.drehtuer.net/` in a desktop browser with the developer console visible and log in with the basic-auth credential.
- [ ] 1.2 Confirm the 2D map draws with explored areas and pins, and the 3D view renders.
- [ ] 1.3 Confirm live updates arrive (a player moving or a pin added in game appears without reload) and the WebSocket to `/ws` stays open.
- [ ] 1.4 Confirm the console shows no `Content-Security-Policy` violations and no failed requests.
- [ ] 1.5 Repeat 1.1-1.2 for `https://valheim.drehtuer.de/`.

## 2. Only if the policy blocks the page

- [ ] 2.1 Replace the `security.conf` include in `roles/valheim/templates/nginx/valheim.conf.j2` with the vhost's own server-level headers and dotfile deny, adding only the source the console named.
- [ ] 2.2 Add a delta for the valheim requirement "Map vhost per served domain", run `invoke lint` and `invoke test-static`, deploy `playbooks/valheim.yml`.
- [ ] 2.3 Confirm with `curl -sI` that the response carries exactly one `Content-Security-Policy`, then repeat section 1.
