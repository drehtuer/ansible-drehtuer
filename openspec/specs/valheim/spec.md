# valheim Specification

## Purpose

Run a modded Valheim dedicated server as a Compose stack, with its BepInEx mods pinned from Thunderstore and a live WebMap of the world served at `valheim.<domain>` behind TLS and HTTP basic auth, and generate the mod list players need to join it.

## Requirements

### Requirement: Opt-in game server playbook
The role SHALL run only through `playbooks/valheim.yml` and SHALL NOT be part of `playbooks/site.yml`, since its first run downloads the game and the mods, which a rebuild of the serving infrastructure has no reason to wait for. It needs the docker and http roles, and the firewall role with the game ports, to have run first.

#### Scenario: Full host build
- **WHEN** `playbooks/site.yml` is run
- **THEN** the Valheim server is neither installed nor changed

### Requirement: Pinned server image
The stack SHALL run `ghcr.io/community-valheim-tools/valheim-server` pinned by tag and by the multi-arch index digest, pulling only when that image is missing. The pinned image SHALL be 1.4.0 or later, which keeps SteamCMD's depot manifests on the data volume so that a re-created container can still update an existing install.

#### Scenario: Converged host
- **WHEN** the role runs and the pinned image is already present
- **THEN** no registry pull happens

#### Scenario: Container re-created after Valheim moved on
- **WHEN** the container is re-created after a game update
- **THEN** the server updates the installed game instead of failing with `Access Denied`

### Requirement: Three directories with separate owners
The role SHALL keep `valheim.compose_dir` (`/etc/valheim`, the repository's compose and environment files, rewritten every run), `valheim.config_dir` (`/srv/valheim/config`, the container's `/config`: worlds, backups, BepInEx configuration and staged mods, mode 0700) and `valheim.data_dir` (`/srv/valheim/data`, the container's `/opt/valheim`: game and BepInEx install, re-downloadable, mode 0700) apart.

#### Scenario: Install tree lost
- **WHEN** `data_dir` is deleted
- **THEN** the next start re-downloads the game and BepInEx, and the worlds and mod configuration under `config_dir` are untouched

#### Scenario: Image chmods config
- **WHEN** the container starts
- **THEN** `/config` stays 0700 because `CONFIG_DIRECTORY_PERMISSIONS` is set to `0700`, and the BepInEx staging directories are 0755 as the image sets them

### Requirement: Container runtime behaviour
The container `valheim` SHALL restart `unless-stopped`, have `SYS_NICE`, get a 2 minute stop grace period so the world is saved on shutdown, and run with `BEPINEX=true` and never Valheim Plus.

#### Scenario: Clean stop
- **WHEN** the stack is stopped or restarted
- **THEN** the server has up to two minutes to write the world before it is killed

#### Scenario: Deliberate stop
- **WHEN** an operator stops the container and the host reboots
- **THEN** it stays stopped

### Requirement: Game ports published on all interfaces
The stack SHALL publish UDP `valheim.server.port` through `port+2` (default 2456-2458: game, Steam query, mod RPC) on every interface. All three SHALL be listed in `firewall.docker.published.udp`, which the firewall role owns and this role does not duplicate; `firewall.rules.udp` does not admit published container ports.

#### Scenario: RPC port missing
- **WHEN** only 2456 and 2457 are admitted
- **THEN** the game plays but WebMap cannot load, which is why all three are required

### Requirement: Map port on loopback only
The WebMap TCP port `valheim.webmap.port` SHALL be published on `127.0.0.1` only and reached solely through the nginx vhost, needing no firewall entry. It SHALL be 8091 rather than the mod's default 3000, which the monitoring role's Grafana holds on loopback; a new loopback service SHALL check `ss -ltn` on the host before taking a port.

#### Scenario: Port collision
- **WHEN** the map port equals another loopback service's port
- **THEN** the container fails to start with `address already in use`

### Requirement: Join password and admin list kept secret
`valheim.server.password` SHALL be required with no default. The password and `valheim.server.admin_ids` SHALL be vaulted in the inventory and written only to `server.env` (mode 0600, task `no_log`), while `compose.yml` stays readable and diffable. The argument spec SHALL NOT mark them `no_log`, since that breaks validation of inline vault values.

#### Scenario: Password missing
- **WHEN** an inventory sets no join password
- **THEN** the role fails at argument validation before any task runs

#### Scenario: Password the server rejects
- **WHEN** the password is shorter than five characters or a substring of the server name
- **THEN** the server refuses to start, so a valid password is part of the inventory contract

### Requirement: Unlisted server
The production and lab servers SHALL set `valheim.server.public` to false, so they are not advertised in the in-game browser; players join by IP with the password.

#### Scenario: Server browser
- **WHEN** a player searches the public server list
- **THEN** the server is not listed, and Join by IP with the password still works

### Requirement: World modifiers through server arguments
World modifiers SHALL be set only through `valheim.server.args`, joined into the image's `SERVER_ARGS`. Any `-preset` SHALL come first, then `-modifier`, then `-setkey`, because a preset silently overwrites earlier modifiers. Production SHALL set `deathpenalty casual`, `resources muchmore`, `raids more` and `portals casual`, with no preset.

#### Scenario: Server start
- **WHEN** the server starts
- **THEN** it logs `Setting world modifier: ...` for each configured modifier

#### Scenario: Flag on an existing world
- **WHEN** a `-setkey` flag is added for a world that already exists
- **THEN** it has no effect, since those flags are read only at world creation, while value-based modifiers take effect on the next start

### Requirement: Admins can adjust the running world
The SteamID64s in `valheim.server.admin_ids` SHALL be passed as the server's admin list, which grants ban, kick and the F5 console commands `setworldmodifier`, `setworldpreset` and `resetworldkeys`.

#### Scenario: Difficulty change without redeploy
- **WHEN** a listed admin runs `setworldmodifier` in the F5 console
- **THEN** the world's setting changes without a playbook run

### Requirement: Mods pinned by version and checksum
Every entry of the top-level `valheim_mods` list SHALL pin a Thunderstore package by name, version and SHA-256 of its zip. The role's `thunderstore_package` module SHALL download it, refuse it if the checksum differs, and stage it under `config_dir/bepinex`. A run whose staged state already matches every pin SHALL make no network request.

#### Scenario: Tampered or changed zip
- **WHEN** a downloaded package's SHA-256 differs from the pin
- **THEN** the run fails and nothing is staged for it

#### Scenario: Converged host
- **WHEN** the per-package state file under `config_dir/thunderstore` matches name, version, checksum, directory and layout, and the owned directories exist
- **THEN** the module reports no change without downloading

#### Scenario: Staging rules change
- **WHEN** the module's layout version is bumped
- **THEN** every package is restaged once

### Requirement: Thunderstore zips mapped the way r2modman installs them
The module SHALL map a package's `plugins/` and loose files to `plugins/<directory>/`, `patchers/` to `patchers/<directory>/`, and merge `config/` into `config_dir/bepinex` itself, matching folder names case-insensitively and accepting backslash separators. It SHALL skip Thunderstore metadata, refuse unsafe paths and `core/` or `monomod/` trees, and unwrap only a folder named after `directory`.

#### Scenario: Asset folder kept
- **WHEN** a package ships `plugins/Bundles/` that the mod loads by name
- **THEN** it is staged as `plugins/<directory>/Bundles/`, not flattened

#### Scenario: Unsupported target
- **WHEN** an archive contains a `core/` tree
- **THEN** the module fails instead of guessing where it belongs

### Requirement: Owned plugin directories replaced whole
On a version change the module SHALL replace the package's `plugins/<directory>` and `patchers/<directory>` whole, by renaming the old tree aside and the new one in, so a file dropped between versions disappears and an interrupted run leaves a complete version in place and is redone next run.

#### Scenario: File removed upstream
- **WHEN** a new version no longer ships a DLL the old one had
- **THEN** that DLL is gone from the staged directory after the run

### Requirement: Host-edited mod config files preserved
Config files a package ships SHALL be tracked by hash. A file edited on the host since it was staged SHALL never be overwritten or removed by the module and SHALL be reported under `kept`; unchanged files a newer version no longer ships SHALL be removed.

#### Scenario: Admin tuned a shipped config
- **WHEN** a package is updated and its shipped config file was edited on the host
- **THEN** the host's version stays and the run reports it under `kept`

### Requirement: Removing a pin removes the mod
The role SHALL unstage every package that has a state file but is no longer in `valheim_mods`, removing its owned directories and its unedited config files, and SHALL then restart the server, whose bootstrap prunes the live copy.

#### Scenario: Entry deleted
- **WHEN** an entry is removed from `valheim_mods` and the playbook runs
- **THEN** the mod is no longer loaded after the restart

### Requirement: Mods staged under config, never the install tree
Mods SHALL be staged under `/config/bepinex`, which the image's bootstrap syncs into the live BepInEx tree on every start and prunes from its own record. The role SHALL NOT bind-mount a host directory onto the install tree's `BepInEx/plugins`, which an image or BepInEx update would orphan under `bepinex.old` without error.

#### Scenario: BepInEx update
- **WHEN** the image installs a new BepInEx or server build
- **THEN** the mods are synced into the new live tree on start

### Requirement: Restart applies mod and environment changes
Staging, unstaging, an owned mod setting or a `server.env` change SHALL notify the `Restart valheim` handler, since BepInEx loads plugins only at start. A run that changes none of these SHALL NOT restart the server.

#### Scenario: Nothing changed
- **WHEN** the playbook runs on a converged host
- **THEN** connected players are not dropped

### Requirement: Dependencies pinned explicitly
The role SHALL NOT resolve Thunderstore dependencies: every dependency SHALL be its own entry in `valheim_mods`, except `denikson-BepInExPack_Valheim`, which the image installs. `invoke valheim-mods` SHALL report pins with a newer release, deprecated packages, and dependencies not pinned at the required version, and SHALL fail on an unmet dependency.

#### Scenario: Library missing
- **WHEN** a pinned package needs a library that is not pinned, or pinned too old
- **THEN** `invoke valheim-mods` lists it and exits non-zero

### Requirement: Mod updates are repository changes
The host SHALL never update a mod by itself. `invoke valheim-mods --update` SHALL move each outdated pin to the latest release, rewriting version and checksum in place in every file that repeats the pins with surrounding comments intact, regenerate the client files, and deploy nothing.

#### Scenario: Update run
- **WHEN** an operator runs `invoke valheim-mods --update`
- **THEN** the pins and client files change in the working tree, and the server changes only after `playbooks/valheim.yml` is run

### Requirement: Mods grouped by who installs them
`valheim_mods` SHALL be grouped under exactly four comment headings - `Libraries.`, `Server only.`, `Server, plus the admin's client.`, `Server, plus every client.` - which are part of the file's format. Library and every-client mods SHALL run at the same version on server and every client; a version bump of one is a bump for every player and SHALL be announced before deploying.

#### Scenario: Heading missing
- **WHEN** a pin has no group heading above it
- **THEN** `invoke valheim-client-mods` fails rather than guessing

### Requirement: Client mod list generated from the pins
`invoke valheim-client-mods` SHALL write `roles/valheim/CLIENT_MODS.md` and the r2modman profile `roles/valheim/drehtuer-valheim.r2z` from the pins: the profile holds the libraries, the every-client mods, the latest BepInExPack and the client-only profile extras; admin-client mods are listed for the admin. The zip SHALL use a fixed timestamp so it changes only with a pin.

#### Scenario: Profile extra needs a newer library
- **WHEN** a profile extra's latest release depends on a library the profile does not carry at that version
- **THEN** the generator fails

### Requirement: WebMap keeps its map data
The WebMap package SHALL be staged with `directory: WebMap`, as `plugins/WebMap`, because the plugin keeps `map_data/` (explored fog, pins, renamed bases, model cache) beside its DLL in the live tree; the image's prune removes only files it synced, so `map_data/` survives.

#### Scenario: WebMap version bump
- **WHEN** the WebMap pin moves to a new version
- **THEN** the explored map and pins are kept

### Requirement: WebMap configuration seeded once
The role SHALL deploy `com.valheimwebmap.server.cfg` with `force: false`, seeding `server_port` (equal to `valheim.webmap.port`), `map_title` and `webmap_url`; afterwards the host's file is authoritative. Fog of war SHALL stay on, and no `announce.token` SHALL be created, so the write endpoints refuse every request.

#### Scenario: Port changed later
- **WHEN** `valheim.webmap.port` is changed on a host with an existing config
- **THEN** `server_port` in the host's file must be edited to match, or the vhost proxies to a port nothing listens on

#### Scenario: Write endpoint called
- **WHEN** a client posts to `/announce`, `/api/rerender` or `/api/reexport`
- **THEN** the mod refuses it

### Requirement: Repository-owned mod settings
Each entry of `valheim_mod_settings` SHALL be written key by key with `ini_file` into `config_dir/bepinex/<file>` under the exact section the mod binds it to, before the server starts; a missing file SHALL be created with that key. All other mod settings SHALL belong to the host. Production owns ServerSideMap `EnableMarkerShare=true`, ContainerSizes wood chest and longship 8x4, and ControlCenter `CarryWeightRate=150`.

#### Scenario: BepInEx rewrites the file
- **WHEN** the server starts and rewrites a config file
- **THEN** the owned key keeps its value and `invoke check-drift` shows no diff

#### Scenario: Longship size
- **WHEN** ContainerSizes' `InventorySize_VikingShip` is set below LongshipUpgrades' upgraded 7x4
- **THEN** the two mods resize empty upgraded longships back and forth, so it SHALL stay at least 7x4

#### Scenario: ControlCenter removed
- **WHEN** ServersideQoL_ControlCenter is to be removed
- **THEN** `CarryWeightRate` is first set back to `NotSet` and the server restarted, since the global key otherwise stays in the world save

### Requirement: Map vhost per served domain
The role SHALL reverse proxy the map at `<valheim.webmap.subdomain>.<domain>` for every entry in `http.domains`, on `http.port_https` with TLS and HTTP/2 over IPv4 and IPv6, including `conf-server/security.conf`, and validate with `nginx -t`. The subdomain SHALL also be listed in `http.letsencrypt.subdomains`.

#### Scenario: Both domains answer
- **WHEN** `valheim.drehtuer.net` or `valheim.drehtuer.de` is requested with credentials
- **THEN** the WebMap page is served with a certificate covering the name

### Requirement: Basic auth is the map's only access control
Every path of the map vhost SHALL require HTTP basic auth against the vault-encrypted `files/nginx/valheim.htpasswd.aes256`, deployed root:www-data mode 0640, because the mod has no authentication and the map shows every player's position in real time.

#### Scenario: No credentials
- **WHEN** the map is requested without credentials
- **THEN** nginx answers 401

### Requirement: Map live updates over WebSocket
The vhost SHALL proxy with HTTP/1.1 and the `Upgrade`/`Connection` headers (the latter from roles/http's `$connection_upgrade` map) so `/ws` upgrades, SHALL set `proxy_read_timeout 1h`, and SHALL leave response buffering on to free the game's embedded HTTP server quickly.

#### Scenario: Quiet server
- **WHEN** no player moves for several minutes
- **THEN** the map's WebSocket stays open and the page keeps updating afterwards

### Requirement: Fresh world needs one restart for the map
After a newly generated world's first start, the operator SHALL restart the container once, because WebMap opens its HTTP listener only when a world is loaded from disk, not when one is generated.

#### Scenario: New world, no listener
- **WHEN** the vhost answers 502 behind correct basic auth on a newly generated world
- **THEN** one container restart fixes it, confirmed by `WebMap: HTTP server listening on port <n>` in the log

### Requirement: World save backed up, server zips not
`/srv/valheim/config/worlds_local` SHALL be in `backup.paths`. The server's own hourly zips under `/srv/valheim/config/backups` SHALL NOT be, since they defeat deduplication; they stay on the host as an internally consistent fallback. WebMap's rendered tiles live under the install path, are not backed up, and are redrawn from the world after an update.

#### Scenario: Torn restore
- **WHEN** a restored world turns out to be torn
- **THEN** the server's hourly zips on the host are the fallback

### Requirement: Content mods are a one-way door for the world
Removing a mod that adds items, pieces, creatures or locations SHALL be treated as destroying that content in the world save. A snapshot of `worlds_local` SHALL exist from immediately before a world's first start with new content mods or a content mod's removal.

#### Scenario: Content mod removed
- **WHEN** a content mod's pin is deleted and the server restarts
- **THEN** the objects it added are dropped on the next save, and only the earlier snapshot restores them

### Requirement: Game updates checked against the mods
The image SHALL update Valheim itself, independently of the mod pins. After any game, BepInEx or mod update the operator SHALL check the log for `Chainloader startup complete` with no failed plugins, since a game update that breaks a mod's patch disables the mod and not the server.

#### Scenario: Game update breaks a mod
- **WHEN** a Valheim update changes what a mod patches
- **THEN** the server keeps running and the failure shows in the chainloader count, fixed by a newer pin
