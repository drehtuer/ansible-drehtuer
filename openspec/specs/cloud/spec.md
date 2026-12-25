# cloud Specification

## Purpose

Install, configure and upgrade a pinned Nextcloud release on nginx, PHP-FPM, PostgreSQL and Redis so that a rebuilt host comes up with the same installation, apps and settings as production, and an upgrade can neither destroy user data nor leave the instance unusable.

## Requirements

### Requirement: Pinned, checksum-verified release
The role SHALL install the Nextcloud release named by `cloud.nextcloud.version`, downloaded from `download.nextcloud.com` and verified against the SHA-256 in `cloud.nextcloud.checksum`, into `cloud.nextcloud.path`, owned by `www-data`. A fresh extract SHALL only happen when `version.php` is absent; changing the pin on an installed host SHALL go through the upgrade path instead.

#### Scenario: Fresh host
- **GIVEN** `cloud.nextcloud.path` contains no `version.php`
- **WHEN** the role runs
- **THEN** the pinned tarball is downloaded, its checksum verified, and it is extracted and chowned to `www-data`

#### Scenario: Checksum mismatch
- **WHEN** the downloaded tarball does not match `cloud.nextcloud.checksum`
- **THEN** the run fails before anything is extracted

### Requirement: Own database and account
The role SHALL create the PostgreSQL database `cloud.postgresql.nextcloud.database`, owned by the account `cloud.postgresql.nextcloud.user`, which authenticates with its vaulted password over loopback, holds no `SUPERUSER`, `CREATEDB`, `CREATEROLE` or `REPLICATION`, and can connect to no other database.

#### Scenario: Database provisioned
- **WHEN** the role runs
- **THEN** the Nextcloud account can use its own database and has no grants on any other

### Requirement: Installer runs unattended on an uninstalled host
When `config/config.php` does not exist, the role SHALL run `occ maintenance:install` against PostgreSQL (`--database pgsql`, host `127.0.0.1`) with the database credentials, the admin account `cloud.nextcloud.admin` and `cloud.nextcloud.data_dir`, without logging its arguments. When `config.php` exists the installer SHALL NOT run and the admin credentials SHALL have no effect.

#### Scenario: Unpacked but not installed
- **GIVEN** the release is extracted and `config/config.php` is absent
- **WHEN** the role runs with a non-empty admin password
- **THEN** Nextcloud is installed and `occ status` reports `installed: true`

#### Scenario: Already installed
- **GIVEN** `config/config.php` exists
- **WHEN** the role runs
- **THEN** the installer is skipped

### Requirement: Refuse to install without an admin password
The role SHALL fail before running the installer when `cloud.nextcloud.admin.password` is empty, rather than create an administrator with no password of its own.

#### Scenario: Empty admin password on an uninstalled host
- **GIVEN** `config/config.php` is absent and `cloud.nextcloud.admin.password` is empty
- **WHEN** the role runs
- **THEN** the run fails with a message asking for a vault-encrypted password, and nothing is installed

### Requirement: Upgrade by bumping the pin
When the installed `versionstring` from `occ status` differs from `cloud.nextcloud.version`, the role SHALL upgrade in this order: maintenance mode on, database dump, download and verify, extract over the old release, stale-file cleanup, `occ upgrade`, then each `cloud.nextcloud.upgrade.repair_commands` entry (`db:add-missing-indices`, `-columns`, `-primary-keys`). Upgrades SHALL be done by bumping the pin, never with Nextcloud's web updater.

#### Scenario: Pin moved up one release
- **GIVEN** the host runs 35.0.2 and the pin says 35.0.3
- **WHEN** the role runs
- **THEN** the host runs 35.0.3 afterwards with `needsDbUpgrade: false` and maintenance mode off

#### Scenario: Converged host
- **GIVEN** the installed version equals the pin
- **WHEN** the role runs twice
- **THEN** the upgrade block is skipped and the second run reports no change

### Requirement: Refuse multi-major upgrades
Before touching anything, the upgrade SHALL fail when the pin is more than one major version ahead of the installed version, because Nextcloud refuses such a jump only after the files have been replaced, leaving the installation unusable.

#### Scenario: Two majors at once
- **GIVEN** the host runs 33.x and the pin says 35.x
- **WHEN** the role runs
- **THEN** the run fails naming both versions, before maintenance mode, dump or extract

### Requirement: Refuse downgrades
Before touching anything, the upgrade SHALL fail unless the pin is strictly newer than the installed version, comparing the whole version and not only the major, and SHALL name the installed version to move the pin to. A host updated outside this repository otherwise looks exactly like one waiting for an upgrade.

#### Scenario: Host updated with the web updater
- **GIVEN** the host runs 34.0.5 and the pin says 34.0.4
- **WHEN** the role or `invoke check-drift` runs
- **THEN** the run fails before the dump or download, telling the operator to move the pin to at least 34.0.5

### Requirement: Database dump before every schema migration
Each upgrade SHALL dump the Nextcloud database, after maintenance mode is on, with `pg_dump --format=custom` run as the system user `postgres` over the socket, to `cloud.nextcloud.upgrade.dump_dir` (root-owned, mode 0700) as `nextcloud-<installed>-to-<pinned>.dump`. Root SHALL open the dump file and receive `pg_dump`'s output, since `postgres` cannot write into that directory. `pg_dump` reads one consistent snapshot, and `peer` needs no password.

#### Scenario: Upgrade from 34.0.3 to 34.0.4
- **WHEN** the upgrade runs
- **THEN** `/var/backups/nextcloud/nextcloud-34.0.3-to-34.0.4.dump` exists before `occ upgrade` starts

### Requirement: Maintenance mode is always switched off
The upgrade SHALL turn maintenance mode off in an `always` section, so an upgrade that fails at any step does not also leave the instance behind a maintenance page.

#### Scenario: Upgrade step fails
- **WHEN** any step of the upgrade fails
- **THEN** maintenance mode is switched off before the run ends

### Requirement: Upgrade extracts over the top and deletes nothing
The upgrade SHALL unpack the new release over the old one and SHALL NOT delete files because the tarball lacks them. The data directory lives inside the installation directory and the tarball contains no `data/` or `config/`, so a delete-what-the-tarball-lacks scheme would delete every user's files. Stale files SHALL be removed only by the manifest-driven cleanup.

#### Scenario: Data inside the installation
- **GIVEN** `cloud.nextcloud.data_dir` is `cloud.nextcloud.path/data`
- **WHEN** an upgrade extracts the new release
- **THEN** no file under `data/` or `config/` is touched

### Requirement: Extraction keeps existing directory ownership
Every extract SHALL use `--strip-components=1 --no-overwrite-dir`, so tar running as root does not hand existing directories (notably `config/`, which the tarball also ships) to root until the chown. Otherwise the five-minutely background job can hit that window and mail "Cannot write into config directory", which maintenance mode does not suppress.

#### Scenario: Background job during an upgrade extract
- **WHEN** the background job runs while the new release is being extracted
- **THEN** `config/` is still owned by `www-data` and the job does not fail on it

### Requirement: Stale files are identified by Nextcloud's manifests
Stale files SHALL be taken only from the `EXTRA_FILE` findings of `occ integrity:check-core --output=json` and `occ integrity:check-app --all --output=json` (exit 0 or 1 is normal; anything else fails), filtered: core findings only under `cloud.nextcloud.integrity.cleanup_prefixes` (`3rdparty`, `core`, `dist`, `lib`, `ocs`), app findings only for apps in the release's `core/shipped.json`. Paths containing `..` or starting with `/` SHALL be refused.

#### Scenario: Administrator-added file
- **GIVEN** a custom theme under `themes/` or a file left in `config/`
- **WHEN** the cleanup runs
- **THEN** that file is left in place even though Nextcloud reports it as extra

#### Scenario: App-store app finding
- **GIVEN** an app installed from the app store (not in `core/shipped.json`) has integrity findings
- **WHEN** the cleanup runs
- **THEN** nothing in that app's directory is removed

#### Scenario: Traversal in a report
- **WHEN** a reported path contains `..` or is absolute
- **THEN** it is never deleted

### Requirement: Each finding stands for all files of its content
Because Nextcloud's report lists one file per distinct content hash and folds every dangling symlink into one `false` entry, the cleanup SHALL also remove every other file in the same tree whose sha512 matches a reported hash, and every dangling link in a tree that reported `false`, but only where the tree's own signed manifest does not list the path and it is not a `signature.json`. Named files SHALL always be included.

#### Scenario: Identical license files
- **GIVEN** an upgrade left 146 identical stale `.license` files in a bundled app, and the new release ships `.license` files with the same text
- **WHEN** one cleanup pass runs
- **THEN** all 146 stale files are removed and none listed in the app's manifest is touched

### Requirement: Cleanup runs in bounded passes, before and after occ upgrade
The cleanup SHALL run as up to `cloud.nextcloud.integrity.max_passes` (120) read-delete-read passes, once after the extract and before `occ upgrade` (a stale migration file can fail the upgrade) and once on every run afterwards. A pass SHALL run only while the previous one found something; that condition SHALL sit inside the included file, since `when` on a looped `include_tasks` is evaluated before any iteration.

#### Scenario: Stale renamed migration
- **GIVEN** the previous release left a migration file the new release renamed
- **WHEN** an upgrade runs
- **THEN** the file is removed before `occ upgrade`, which does not fail with "Migration step ... is unknown"

#### Scenario: Clean installation
- **WHEN** the role runs against an installation with no findings
- **THEN** only the first pass calls `occ` and the rest are skipped

### Requirement: Stale-file removal is batched and visible under check mode
Removal SHALL be a batched `rm -f --` of at most 200 paths per call, so the pre-upgrade pass does not keep the instance in maintenance mode for minutes. Under check mode only the first pass SHALL run and the files it would remove SHALL be reported as changes.

#### Scenario: Drift check with stale files
- **GIVEN** stale files exist
- **WHEN** `invoke check-drift` runs
- **THEN** the files are listed once as pending changes and nothing is deleted

### Requirement: Integrity result is refreshed after a cleanup
When any pass removed files, the role SHALL re-run `occ integrity:check-core` and `occ integrity:check-app --all`, because the admin overview shows the stored result and would otherwise keep a resolved warning up, hiding the next real integrity failure.

#### Scenario: Files removed
- **WHEN** a run removed stale files
- **THEN** the admin overview reflects the new, clean result without a manual rescan

### Requirement: Dedicated PHP-FPM pool
The role SHALL detect the PHP version at run time (also under check mode) and SHALL run Nextcloud in its own PHP-FPM pool named `nextcloud` on `/run/php/nextcloud-fpm.sock` with the `cloud.php.pool` limits; the pool SHALL NOT be named `www`, which the distribution already ships. The FPM configuration SHALL be validated with `php-fpm<version> -t` on every run.

#### Scenario: Malformed pool file
- **WHEN** the pool configuration does not parse
- **THEN** the run fails at validation instead of reporting success with php-fpm down

### Requirement: PHP settings as a drop-in for FPM and CLI
PHP tuning (`memory_limit`, opcache, `apc.enable_cli = 1`) SHALL be a `conf.d/99-nextcloud.ini` drop-in deployed to both the FPM and the CLI SAPI, never an edit to the package-owned `php.ini`, because the background job and `occ` run under the CLI, where APCu is otherwise off. The role SHALL install the PHP modules Nextcloud needs, including `php-apcu` and `php-redis`.

#### Scenario: occ uses the local cache
- **WHEN** `occ` or `cron.php` runs
- **THEN** APCu is enabled in that process

### Requirement: Role-owned settings live in config drop-ins
Every Nextcloud setting the role owns SHALL be written to its own `config/*.config.php` file (`cache`, `domains`, `proxy`, `logging`, `trashbin`, `integrity`, `smtp`), owned by `www-data`, mode 0640 and validated with `php -l`. The role SHALL NOT write `config.php`. A drop-in overrides the same key in `config.php`, so a value changed there with `occ config:system:set` or the web form does not last.

#### Scenario: Setting changed in the web form
- **GIVEN** a key the role manages through a drop-in
- **WHEN** someone changes it in the admin web form
- **THEN** the drop-in's value stays in effect

### Requirement: APCu and Redis caching
`cache.config.php` SHALL configure APCu as `memcache.local` and Redis as `memcache.distributed` and `memcache.locking`, using the host and port from `database.redis` and the logical database `cloud.redis.dbindex` (1), so that flushing Nextcloud's cache cannot touch RSpamd's data in database 0.

#### Scenario: Admin overview
- **WHEN** the admin overview is opened
- **THEN** it reports no missing memory cache

### Requirement: Trusted domains are derived and role-owned
`domains.config.php` SHALL set `trusted_domains` to `cloud.<domain>` for every entry of `http.domains` plus every name of each `http.sites` entry with `include_locations` set, and `overwrite.cli.url` to `https://cloud.<first domain>`. This list replaces the one in `config.php`, so a name added there by hand stops working until it is in the inventory.

#### Scenario: New domain
- **WHEN** a domain is added to the inventory and the role runs
- **THEN** `cloud.<new domain>` is accepted by Nextcloud without further edits

### Requirement: Nextcloud rotates its own log
`logging.config.php` SHALL set `log_rotate_size` to `cloud.nextcloud.log_rotate_size` (100 MiB), because Nextcloud logs inside the data directory where no packaged logrotate applies and an unset value disables rotation. Retention is Nextcloud's: one previous file.

#### Scenario: Log exceeds the threshold
- **WHEN** `nextcloud.log` exceeds the threshold and a new line is logged
- **THEN** it is renamed to `nextcloud.log.1` and a fresh log is started

### Requirement: Deleted files leave the trash after a fixed time
`trashbin.config.php` SHALL set `trashbin_retention_obligation` to `auto, <cloud.nextcloud.trash_max_age_days>` (30), so Nextcloud's background job removes items older than that from every account's trash. Unset, Nextcloud removes them only when space runs short.

#### Scenario: Item older than the limit
- **GIVEN** a file was deleted more than `cloud.nextcloud.trash_max_age_days` days ago
- **WHEN** the trash background job runs
- **THEN** the file is gone from the trash

#### Scenario: Item within the limit
- **GIVEN** a file was deleted fewer days ago than the limit
- **WHEN** the trash background job runs
- **THEN** it can still be restored from the trash

### Requirement: Scheduled integrity check is configurable
`integrity.config.php` SHALL set `integrity.check.scheduled` from `cloud.nextcloud.integrity_check_scheduled`, which is `false` because the nightly `CheckCodeIntegrityJob` hangs at 100 % of a core and accumulates one stuck process per night. The integrity check SHALL remain available on demand from the admin overview and `occ integrity:check-core` / `integrity:check-app`.

#### Scenario: Nightly job disabled
- **GIVEN** `cloud.nextcloud.integrity_check_scheduled` is `false`
- **WHEN** the nightly background job runs
- **THEN** no code integrity check is started by it

### Requirement: Outgoing mail through loopback Postfix
`smtp.config.php` SHALL send Nextcloud's own mail via SMTP to `cloud.smtp.host`:`cloud.smtp.port` (`127.0.0.1:25`) without authentication, from `cloud.smtp.from_address@cloud.smtp.domain`, with `mail_smtpstreamoptions.ssl.peer_name` set to `cloud.smtp.tls_name` (`mail.<domain>`). STARTTLS stays verified: Postfix offers it on loopback and its certificate does not name `127.0.0.1`.

#### Scenario: Password reset mail to an external domain
- **WHEN** Nextcloud sends mail to a recipient outside the served domains
- **THEN** Postfix accepts it from `127.0.0.1` over verified TLS and relays it

### Requirement: Client Push daemon
The role SHALL install the `notify_push` app and run its bundled binary for the host architecture as the systemd service `notify_push` (user `www-data`, `BIND=127.0.0.1`, `PORT=cloud.push.port`), reading Nextcloud's own `config.php` and, with `--glob-config`, the `*.config.php` files beside it, and restart it when the unit changes. The Redis settings, `cloud.redis.dbindex` included, are in `cache.config.php` only. The cloud vhost SHALL proxy `/push/` to it with WebSocket upgrade headers.

#### Scenario: Push port from outside
- **WHEN** a remote host connects to `cloud.push.port` on a public address
- **THEN** nothing is listening there

#### Scenario: Host built from scratch
- **GIVEN** a `config.php` written by the installer, without Redis settings
- **WHEN** the daemon starts
- **THEN** it uses the Redis database Nextcloud uses, and the self-test passes

### Requirement: Client Push is self-tested on every run
After `nginx -t` passes and pending handlers are flushed, the role SHALL run `occ notify_push:setup https://cloud.<domain>/push` and fail the run when its self-test fails. The path SHALL be exactly `/push`, which the self-test expects.

#### Scenario: Broken push path
- **WHEN** Redis, the database, the callback to Nextcloud, the proxy chain or the TLS verification of `cloud.<domain>` fails
- **THEN** `notify_push:setup` fails the run

### Requirement: Trusted proxies cover this host only
`proxy.config.php` SHALL list `127.0.0.1`, `::1` and the host's public `ip_v4` and `ip_v6` as `trusted_proxies`, deployed before the push self-test, because the daemon calls back through the public name and forwards the client address in `X-Forwarded-For`. No other address SHALL be trusted.

#### Scenario: Push events attributed to clients
- **WHEN** the push daemon forwards a client request
- **THEN** Nextcloud attributes it to the client's address, not to the push server

### Requirement: nginx vhost and path location
The role SHALL own the `php-handler` upstream (`conf.d/nextcloud-fpm.conf`), a `cloud.conf` vhost serving `cloud.<domain>` for every `http.domains` entry on `http.port_https` over IPv4 and IPv6, and the `/nextcloud` location linked into `locations-enabled`. Internal paths (`config`, `data`, `lib`, `3rdparty`, `occ`, dotfiles, ...) SHALL answer 404, and nginx SHALL be validated with `nginx -t`.

#### Scenario: Request for the data directory
- **WHEN** a client requests `https://cloud.<domain>/data/` or `/nextcloud/config/config.php`
- **THEN** nginx answers 404

### Requirement: Security headers on every Nextcloud response
Every location in the cloud vhost and the `/nextcloud` location that declares its own `add_header` SHALL repeat `Strict-Transport-Security "max-age=31536000; includeSubDomains"`, since nginx drops inherited headers there. HSTS SHALL NOT carry `preload`. The vhost SHALL NOT include `conf-server/security.conf`, whose Content-Security-Policy would intersect with Nextcloud's own and break the app.

#### Scenario: Static asset
- **WHEN** a client fetches a `.js` or `.png` asset from Nextcloud
- **THEN** the response carries the HSTS header

### Requirement: One background job, in /etc/cron.d
The role SHALL run `php -f <path>/cron.php` as `www-data` at `cloud.nextcloud.cron_minute` (`*/5`) from `/etc/cron.d/nextcloud_cron`, and SHALL remove the legacy "Nextcloud cron job" and "Nextcloud background job" entries from `www-data`'s own crontab with tasks that omit `cron_file`. Adding `cron_file` to an existing cron task orphans the old entry rather than moving it.

#### Scenario: Legacy crontab entry
- **GIVEN** `www-data`'s crontab still holds a Nextcloud background job
- **WHEN** the role runs
- **THEN** that entry is removed and the job runs only from `/etc/cron.d/nextcloud_cron`

### Requirement: No scheduled job rewrites the installation
The role SHALL remove the "Remove iCCP profiles from PNG files" job from both `/etc/cron.d/nextcloud_iccp_cleanup` and `www-data`'s crontab, and SHALL NOT install any scheduled job scoped to the installation root: such a job reaches signed application code and user data alike.

#### Scenario: Old PNG job present in either place
- **WHEN** the role runs
- **THEN** no `mogrify` job remains in `/etc/cron.d` or in `www-data`'s crontab

### Requirement: Updater backups are pruned
The role SHALL keep only the newest `cloud.nextcloud.updater.keep_backups` (0) of Nextcloud's own updater backups, found non-recursively as `nextcloud-*` directories under `<data_dir>/updater-<instanceid>/backups`, with the instance id read from `occ`. Nothing outside that directory SHALL be matched. The find SHALL run under check mode so drift shows what would go.

#### Scenario: Updater left backups
- **GIVEN** three `nextcloud-*` backups exist and `keep_backups` is 0
- **WHEN** the role runs
- **THEN** all three directories are removed and nothing else under `data/` is touched

### Requirement: Listed apps are installed and enabled
Every id in `cloud.apps` (`calendar`, `checksum`, `contacts`, `files_pdfviewer`, `files_sharing`, `gpoddersync`, `mail`, `music`, `tasks`) SHALL be installed with `occ app:install` unless its `appinfo/info.xml` exists, then enabled if `occ app:list` (read after the installs, also under check mode) shows it disabled. An unknown id or one with no release for the pinned Nextcloud SHALL fail the run.

#### Scenario: App disabled in the web UI
- **GIVEN** `calendar` is installed but disabled
- **WHEN** the role runs
- **THEN** `calendar` is enabled and reported as a change

#### Scenario: Freshly installed app
- **WHEN** the role installs an app from the list
- **THEN** it is not re-enabled, and the run reports only the install

### Requirement: Removing an app from the list uninstalls nothing
The role SHALL NOT disable or remove an app because its id was removed from `cloud.apps`, and SHALL NOT install, update or remove app-store apps that are not listed, since an installed app holds user data.

#### Scenario: Id removed from the inventory
- **WHEN** `music` is removed from `cloud.apps` and the role runs
- **THEN** the Music app stays installed and enabled

### Requirement: gpoddersync episode actions are not silently lost
When gpoddersync is installed and its `<dbtableprefix>gpodder_episode_action` table exists, the role SHALL widen `podcast`, `episode` and `guid` to `VARCHAR(1000)`, keeping each column's collation and nullability, on every run where `episode` is narrower, so long signed enclosure URLs are stored rather than discarded with a 200 answer. On PostgreSQL, raising a `VARCHAR` length rewrites no table and no index refuses it.

#### Scenario: App update recreates narrow columns
- **GIVEN** an app update reset the columns to `VARCHAR(500)`
- **WHEN** the role runs
- **THEN** the columns are widened again and a 600-character episode URL is stored

#### Scenario: Converged host
- **GIVEN** `episode` is already 1000 wide
- **WHEN** the role runs
- **THEN** no statement is executed

### Requirement: Mail importance classification is off by default
When the Mail app is installed, the role SHALL set Mail's `importance_classification_default` to `cloud.mail.classify_importance` (off), comparing meanings (`0`/`no`/`false` vs `1`/`yes`/`true`) and treating an empty read as needing a write, since an absent key leaves Mail's default (on) in force. Otherwise the classifier sets the IMAP keyword `$label1` that clients show as "Important".

#### Scenario: Converged host
- **GIVEN** the stored value reads back as `0` and the wanted value is off
- **WHEN** the role runs twice
- **THEN** both runs report no change

#### Scenario: Mail app not installed
- **WHEN** `mail` is not installed
- **THEN** no Mail setting is written

#### Scenario: Account created before the default was set
- **GIVEN** a Mail account whose own `classification_enabled` column is on
- **WHEN** the role sets the app default to off
- **THEN** that account keeps classifying, since no `occ` command exposes the per-account column and the role does not write it directly

### Requirement: Local remote servers stay refused
The role SHALL NOT set `allow_local_remote_servers`, which governs every outbound connection Nextcloud makes. Mail accounts SHALL reach this host's IMAP and ManageSieve through its public name, which resolves to this host and matches the certificate.

#### Scenario: Sieve configured with the loopback address
- **WHEN** a user enters `127.0.0.1` as the Sieve host in Nextcloud Mail
- **THEN** Nextcloud refuses the connection, and entering the public name works

### Requirement: OCR tooling
The role SHALL install `ocrmypdf` and `tesseract-ocr-<lang>` for every `cloud.ocr.languages` entry (`eng`, `deu`), which Nextcloud finds on `$PATH`.

#### Scenario: German language data
- **WHEN** `deu` is listed in `cloud.ocr.languages`
- **THEN** `tesseract-ocr-deu` is installed

### Requirement: Drift checks read the live state
Every read the role's decisions depend on (PHP version, `occ status`, app list, Mail setting, gpoddersync column width and indexes, integrity results, updater backups) SHALL run under check mode, so `invoke check-drift` evaluates real conditions. A `command` or `postgresql_query` write reports *skipped* in check mode whether guarded out or deferred, so the read's `-v` output is the authoritative answer.

#### Scenario: Drift in a command-managed setting
- **WHEN** a check-mode run with `-v` happens while the Mail default is wrong
- **THEN** the read task prints the live value, even though the write is shown as skipped

### Requirement: gpoddersync uniqueness covers the whole value
The role SHALL replace each unique index gpoddersync defines on `<dbtableprefix>gpodder_episode_action` over a widened column with a unique index of the same name that keeps the other columns and indexes an md5 of each widened column, re-asserted on every run. No value length can then exceed PostgreSQL's btree entry limit (about 2.7 kB), and uniqueness stays on the whole value. The statements SHALL use Nextcloud's own account.

#### Scenario: Very long episode URL
- **WHEN** a client stores an episode action whose `episode` value is 1000 characters long and, made of three-byte UTF-8 characters, 3000 bytes
- **THEN** the action is stored, and storing the same action again is rejected as a unique violation, which gpoddersync treats as an update

#### Scenario: App update recreates the original index
- **GIVEN** an app update recreated gpoddersync's own unique index
- **WHEN** the role runs
- **THEN** the original index is replaced again, under its own name, and exactly one unique index covers those columns
