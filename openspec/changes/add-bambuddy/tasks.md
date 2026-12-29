# Tasks

## 1. Go or no-go

- [x] 1.1 (done: the FRITZ!Box always gives the printer the same address, and 8883, 990 and 6000 all connect from a bridge-network container on `carcosa`, through `wg0`) Give the A1 a fixed address in the FRITZ!Box. On `carcosa`, check the ports from a container on a bridge network, as Bambuddy will use them: `docker run --rm busybox nc -zv -w 5 <printer> 8883`, then 990 and 6000. Verify all three connect. If not, find out whether the FRITZ!Box, the firewall or the printer refuses, and stop here until it is solved.
- [x] 1.2 On `yuggoth`, run the pinned slicer by hand on an internal network with `cap_drop: ALL`, `no-new-privileges` and the limits. Verify `/health` answers and an STL slices for the A1. If a capability is needed, record it in `design.md` and the spec.

## 2. Role

- [x] 2.1 Create `roles/bambuddy` (`defaults`, `meta/argument_specs.yml`, `tasks`, `handlers`, `templates`) with one dict `bambuddy`: the two images, directories, port 8000, limits, subdomain, administrator. Assert first: tunnel and names, password set, both tags of one release. Verify each failure on `yuggoth`.
- [x] 2.2 Add the Compose template with the networks, limits and capabilities of `design.md` and `SLICER_API_URL`. Verify on `yuggoth`: `ss -ltn` shows 8000 on `127.0.0.1` only, the slicer has no published port, and Bambuddy's container reaches the slicer's `/health`.
- [x] 2.3 Create the login through the setup API (`no_log`), assert `auth_enabled`, then write the vhost and run `nginx -t`. Verify that the API answers 401 without a login, that a second run reports no change, and that `invoke check-drift` prints no secret.
- [x] 2.4 Render the templates in `tests/static.yml` and assert the loopback port, the internal network, the limits and the capabilities. Verify `invoke test-static` passes.
- [x] 2.5 Group both images in `.github/renovate.json5` and teach it the `bambuddy-X.Y.Z` tags. Verify with a Renovate dry run that one pull request would move both.
- [x] 2.6 Add `playbooks/bambuddy.yml` with `deploy_stamp` and import it in `playbooks/site-web.yml` after `artifact_keeper`. Verify `invoke lint` passes.
- [x] 2.7 Document in `doc/` and `README.adoc` (AsciiDoc): adding the printer, choosing OrcaSlicer, turning on _Use Slicer API_ and the scheduled backup, checking the bed before a print, updating, restoring. Verify `invoke docs` renders without warnings.

## 3. Name, secret and backup

- [x] 3.1 Add `bambuddy` to `http.letsencrypt.subdomains` (carcosa, testlab, test), as a CNAME to both zones in `inventories/host_vars/carcosa/nsd.yml` with both serials raised, and to `dns.vpn.local_names` (all, test). Verify `invoke test-static` and `invoke lint` pass.
- [ ] 3.2 (production done: vaulted and in `carcosa.kdbx`. Still to do: `testlab.kdbx`, and the final `invoke keepass-sync`) Vault the administrator's password for production and add it to `carcosa.kdbx`, and the testlab's to `testlab.kdbx` (`invoke keepass-sync --apply`; the steps are in `doc/BAMBUDDY.adoc`). Until then the role refuses to run on production. Verify `invoke keepass-sync` reports no difference.
- [x] 3.3 Add `/var/lib/bambuddy/data/backups` to `backup.paths` in every inventory copy. Verify on `yuggoth` that a snapshot holds a backup file and that it restores into a new instance.

## 4. Production

- [ ] 4.1 Run `nsd`, `http`, `dns`, `bambuddy` and `backup` with `--hosts=production`. Verify the certificate names `bambuddy.<domain>`, the phone reaches the login page through WireGuard on mobile data, and a client outside the tunnel does not.
- [ ] 4.2 Add `bambuddy.<domain>` for both domains to the Pi-hole in ansible-pihole (A `10.7.0.1`, AAAA `fd9c:a40e:a2a8::1`). Verify a home device without WireGuard loads the login page.
- [ ] 4.3 Add the A1 in Bambuddy and print a file that is already sliced from the phone. Verify that Home Assistant keeps its connection during the print, and whether both can show the camera at once; record it in the documentation.
- [ ] 4.4 Set _Preferred Slicer_ to OrcaSlicer, turn on _Use Slicer API_, slice and print an STL from the phone, then slice a large project saved in the slicer the owner uses. Note the peak memory from `docker stats` and adjust the limits if needed.
- [ ] 4.5 Turn on Bambuddy's scheduled backup (01:30, keep 2). Verify the next restic snapshot holds the file.
- [ ] 4.6 Run `invoke lint` and `invoke test-static` once more, then `invoke clean`.
