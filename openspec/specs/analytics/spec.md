# analytics Specification

## Purpose

Publish a GoAccess report of the nginx access logs at `weblog.<domain>` for every served domain, behind TLS and HTTP basic auth, so the operator can see what is requested, from where, by whom and on which of the served names.

## Requirements

### Requirement: Report rebuilt from the retained logs
The role SHALL rebuild the report on every run from the live access log (`analytics.access_log`) and its rotated generations, oldest first, reparsing the whole retained window. It SHALL NOT accumulate incrementally (`--persist`/`--restore`), so that the report is a pure function of the files on disk and is reproducible by deleting it and running again.

#### Scenario: Plain and compressed generations are both read
- **GIVEN** nginx's logrotate keeps the newest rotation uncompressed (`delaycompress`) and older ones gzipped
- **WHEN** the report script runs
- **THEN** it looks for both `<log>.N.gz` and `<log>.N` at each index from `analytics.rotations` down to 1, then the live log, and pipes them through `zcat --force` into GoAccess

#### Scenario: Report is reproducible
- **WHEN** the report file is deleted and the service is run again
- **THEN** the same page is produced from the same retained logs

#### Scenario: No log present
- **WHEN** neither the live log nor any rotated generation exists
- **THEN** the script logs that there is nothing to report and exits 0

### Requirement: Report window bounded by nginx retention
The role SHALL only read the nginx logs; it SHALL NOT rotate, truncate or delete anything under `/var/log/nginx`, and SHALL NOT edit `/etc/logrotate.d/nginx`, which is a dpkg conffile of the nginx package. The report's history is therefore bounded by nginx's packaged retention (14 rotations plus the live file).

#### Scenario: Rotations above retention are harmless
- **WHEN** `analytics.rotations` is set higher than the number of generations logrotate keeps
- **THEN** the missing generations are skipped and the report still builds

### Requirement: Report independent of the global GoAccess config
The report script SHALL pass `--no-global-config` and spell out every option it uses, so that a package upgrade of `/etc/goaccess/goaccess.conf` cannot change the report.

#### Scenario: Package config changes
- **WHEN** the goaccess package ships a different global configuration
- **THEN** the report is generated with the same options as before

### Requirement: Log format coupled to roles/http
The GoAccess log format in the report script SHALL match `log_format main` in roles/http's static `files/nginx.conf`, including the trailing `host=%v` field. Because GoAccess matches the format against a prefix of each line, the two SHALL be changed together.

#### Scenario: Trailing host field dropped
- **WHEN** the `host=%v` field is missing from the report's format
- **THEN** GoAccess raises no error but the Virtual Hosts panel is silently absent, so this field SHALL be kept

#### Scenario: Early mismatch
- **WHEN** the format mismatches early in the line
- **THEN** GoAccess finds no parseable lines and the run fails loudly

### Requirement: Visitor privacy in the report
The report SHALL truncate client addresses before writing them (`--anonymize-ip`: the last IPv4 octet and the IPv6 interface half) when `analytics.anonymize_ip` is true, SHALL drop crawlers before counting when `analytics.ignore_crawlers` is true, and SHALL NOT resolve addresses to hostnames (`--with-output-resolver` is not passed).

#### Scenario: Address truncated
- **WHEN** a request from `198.51.100.5` or `2001:db8::99` is reported
- **THEN** the report shows `198.51.100.0` or `2001:db8::`

#### Scenario: Geolocation unaffected by anonymisation
- **GIVEN** geolocation is enabled
- **WHEN** addresses are anonymised
- **THEN** they are still geolocated, because GoAccess resolves during parsing and anonymises on output

### Requirement: Host's own traffic excluded
Requests from every address in `analytics.exclude_ips` SHALL be dropped before counting. The production and lab inventories SHALL list the host's own `ip_v4` and `ip_v6`, because the monitoring role's blackbox probes reach nginx from the host's public address and would otherwise dominate the report.

#### Scenario: Monitoring probes are not counted
- **WHEN** the blackbox exporter on the host probes a public name
- **THEN** that request does not appear in the report's totals

### Requirement: Atomic publication of the report
The script SHALL write the report to a temporary dotfile inside `analytics.report_dir`, make it mode 0644, and rename it over `analytics.report_file`, so nginx never serves a partially generated page. A failed run SHALL remove its temporary file.

#### Scenario: Run in progress
- **WHEN** a browser requests the report while a rebuild is running
- **THEN** it receives the previous complete report, and the temporary file is unreachable because the vhost denies dotfiles

### Requirement: Scheduled rebuild away from log rotation
The report SHALL be rebuilt by a systemd timer `analytics.timer` (OnCalendar `analytics.schedule.on_calendar`, default `*:20`, `Persistent=true`, `RandomizedDelaySec` from `analytics.schedule.randomized_delay`) running the one-shot `analytics.service`. The schedule SHALL avoid midnight, when nginx's logs are rotated and compressed.

#### Scenario: Host down at the scheduled moment
- **WHEN** the host was off when a run was due
- **THEN** the timer runs the missed rebuild after boot

#### Scenario: Rotation race avoided
- **WHEN** logrotate compresses the previous day's log at midnight
- **THEN** no report run is reading a half-written `.gz`, so a failed `analytics.service` is a real fault worth the `SystemdUnitFailed` alert

### Requirement: First report built at deploy
The role SHALL run the report script once during deployment when the report file does not exist yet, so the vhost does not answer 404 until the first timer run. Every later rebuild SHALL belong to the timer.

#### Scenario: Fresh host
- **WHEN** the role runs on a host with no report
- **THEN** the report exists when the run finishes, and this task reports changed only on that first run

### Requirement: Report script validated before installation
The role SHALL install the report script to `/usr/local/bin/analytics-report` only after it passes `bash -n`.

#### Scenario: Template renders invalid shell
- **WHEN** the rendered script has a syntax error
- **THEN** the deploy fails and the previously installed script stays in place

### Requirement: Sandboxed report service
`analytics.service` SHALL run as root at low priority (`Nice=10`, idle I/O class) and SHALL be sandboxed because GoAccess parses attacker-chosen bytes: `ProtectSystem=strict` with `analytics.report_dir` as the only writable path, `RestrictAddressFamilies=AF_UNIX`, `NoNewPrivileges`, `PrivateTmp`, `PrivateDevices`, `ProtectHome`, `MemoryDenyWriteExecute`, and kernel/cgroup protections. It SHALL be ordered after, not dependent on, nginx.

#### Scenario: Network access attempted
- **WHEN** the GoAccess process tries to open an IP socket
- **THEN** the kernel refuses it

#### Scenario: nginx is down
- **WHEN** nginx is stopped
- **THEN** the report is still rebuilt from the logs on disk

### Requirement: Report vhost per served domain
The role SHALL serve `analytics.report_dir` as a static site at `<analytics.subdomain>.<domain>` for every entry in `http.domains`, on `http.port_https` with TLS and HTTP/2 over both IPv4 and IPv6, and SHALL validate the nginx configuration with `nginx -t` after deploying it. The subdomain SHALL also be listed in `http.letsencrypt.subdomains` so the certificate covers it.

#### Scenario: Both domains answer
- **WHEN** `weblog.drehtuer.net` or `weblog.drehtuer.de` is requested over HTTPS
- **THEN** the same report vhost answers with a certificate covering the name

#### Scenario: Broken config
- **WHEN** the rendered vhost is invalid
- **THEN** `nginx -t` fails the run instead of a reload silently keeping the old config

### Requirement: Basic auth is the access control
Every path of the report vhost SHALL require HTTP basic auth against `/etc/nginx/sites-available/analytics.htpasswd`, decrypted at deploy time from the vault-encrypted `files/nginx/analytics.htpasswd.aes256`, owned root:www-data and mode 0640, and linked into `sites-enabled`.

#### Scenario: No credentials
- **WHEN** the report is requested without credentials
- **THEN** nginx answers 401

#### Scenario: Credential replaced
- **WHEN** the encrypted htpasswd file changes in the repository
- **THEN** the next run replaces the deployed file and reloads nginx

### Requirement: Vhost security headers with eval allowed
The report vhost SHALL NOT include `conf-server/security.conf`; it SHALL instead declare that file's headers and dotfile deny itself, once at server level, with `script-src` widened by `'unsafe-eval'` and nothing else, because the report's bundled Hogan compiles templates with `new Function()`. No location in the vhost SHALL declare its own `add_header`.

#### Scenario: Exactly one policy
- **WHEN** the report is fetched
- **THEN** the response carries exactly one `Content-Security-Policy`, containing `'unsafe-eval'`, and the HSTS header `max-age=31536000; includeSubDomains` without `preload`

#### Scenario: Page renders in a browser
- **WHEN** the report is opened in a browser with the console visible
- **THEN** the panels render instead of an endless spinner, which a status-code check cannot prove

#### Scenario: Dotfile requested
- **WHEN** a path starting with a dot other than `.well-known` is requested
- **THEN** nginx answers 403

### Requirement: Vhost does not log its own requests
The report vhost SHALL set `access_log off`, so reading the report does not count towards it.

#### Scenario: Failed login still banned
- **WHEN** a client fails basic auth on the report vhost
- **THEN** the failure is still written to nginx's `error.log` and counted by fail2ban's `nginx-http-auth` jail, while 404s on this vhost do not reach the `nginx-404` jail

### Requirement: Name distinct from the monitoring vhost
The default and deployed subdomain SHALL be `weblog`, not `stats`, so it cannot be confused with the monitoring role's `status.<domain>` Grafana vhost, which sits behind a different password.

#### Scenario: Renaming tempted
- **WHEN** a change proposes renaming the report vhost to match `status`
- **THEN** it is rejected for this reason

### Requirement: Geolocation is opt-in
When `analytics.geoip.enabled` is false the role SHALL install no geoipupdate package, write no MaxMind credentials and enable no GeoIP timer, and the report SHALL be built without any `--geoip-database`. Turning it off after it was on SHALL NOT uninstall geoipupdate, remove `/etc/GeoIP.conf` or stop its timer. The lab SHALL keep it off, since the MaxMind credentials are production's.

#### Scenario: Never enabled
- **WHEN** the role runs with geolocation disabled on a fresh host
- **THEN** no geoipupdate package, `/etc/GeoIP.conf` or GeoIP timer exists, and the report has no geolocation panels

#### Scenario: Disabled after being enabled
- **WHEN** geolocation is switched off on a host that had it
- **THEN** the report stops reading the databases, while geoipupdate, its configuration and its timer are left as they were

### Requirement: GeoIP credentials stay secret
With geolocation enabled, the role SHALL install `geoipupdate` and write `/etc/GeoIP.conf` as root, mode 0600, with `no_log` on the task so `invoke check-drift` cannot print the licence key. The account id and licence key SHALL exist only as `!vault` values in the production inventory. The file SHALL set `DatabaseDirectory` explicitly to `analytics.geoip.database_dir` (`/var/lib/GeoIP`), matching the packaged unit's `ReadWritePaths`.

#### Scenario: Drift check
- **WHEN** `invoke check-drift` runs with a changed GeoIP.conf
- **THEN** the diff is censored

### Requirement: Packaged GeoIP updater used as shipped
The role SHALL enable and start the packaged `geoipupdate.timer` rather than shipping its own unit, and SHALL NOT remove the package's `/etc/cron.d/geoipupdate`, which guards itself against running under systemd. It SHALL run `geoipupdate` once at deploy when the first configured edition's `.mmdb` file is absent, and leave every later refresh to the timer.

#### Scenario: First enable
- **WHEN** geolocation is enabled on a host without databases
- **THEN** the databases are downloaded during the run instead of at the timer's next Wednesday or Saturday

### Requirement: Reported editions must be downloaded
The role SHALL fail before changing anything for geolocation if `analytics.geoip.report_editions` names an edition that is not in `analytics.geoip.editions`. Report editions are named, not given as paths.

#### Scenario: Typo in a report edition
- **WHEN** `report_editions` lists an edition geoipupdate is not asked to fetch
- **THEN** the run fails naming it, rather than the panel silently never appearing

### Requirement: City database before Country
The role SHALL refuse a `report_editions` list that puts `GeoLite2-Country` before `GeoLite2-City`, because GoAccess uses the first geolocation database and ignores later ones, which would make every city read `N/A` indistinguishably from a gap in the free data.

#### Scenario: Wrong order
- **WHEN** `report_editions` is `[GeoLite2-Country, GeoLite2-City]`
- **THEN** the run fails and tells the operator to put City first or drop Country

### Requirement: Stale GeoIP databases removed safely
The role SHALL delete `.mmdb` files in the database directory that no configured edition produces, since geoipupdate never removes them. It SHALL first assert that the deletion would leave at least as many databases as `editions` lists, and delete nothing if not. The wanted-path list SHALL be defined once in the role's `vars/` and built without regex backreferences.

#### Scenario: Edition dropped from the list
- **WHEN** an edition is removed from `analytics.geoip.editions`
- **THEN** its `.mmdb` file is deleted on the next run

#### Scenario: Selection bug
- **WHEN** the computed stale list would include configured databases
- **THEN** the count assert fails and no database is deleted

### Requirement: Missing database costs one panel
The report script SHALL pass `--geoip-database` once per entry in `report_editions`, in order, and only for files that exist; a missing file SHALL be logged and skipped, because GoAccess treats an unopenable database as fatal.

#### Scenario: Download failed overnight
- **WHEN** one configured database file is missing
- **THEN** the report is still built, without that database's panel

### Requirement: Production geolocation editions
The production inventory SHALL download `GeoLite2-City` and `GeoLite2-ASN` and report both, City first. `GeoLite2-Country` SHALL NOT be downloaded there, since City carries the same country data. ASN is what distinguishes hosting networks from residential visitors.

#### Scenario: Production report
- **WHEN** the report is built on `carcosa`
- **THEN** it shows Geo Location with cities and an ASN panel
