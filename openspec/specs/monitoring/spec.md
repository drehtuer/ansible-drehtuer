# monitoring Specification

## Purpose

Collect metrics about the host and the services it runs, alert on them by mail through the local Postfix, probe the served names end to end, and present it all in Grafana at `status.<domain>` (`roles/monitoring`, `playbooks/monitoring.yml`).

## Requirements

### Requirement: Every monitoring listener is on loopback
Prometheus (9090), Alertmanager (9093), node_exporter (9100), Grafana (3000), the blackbox exporter (9115) and every service exporter SHALL bind `127.0.0.1` only, and `roles/firewall` SHALL open no port for any of them. The role SHALL own each binding explicitly rather than inherit it, because the packaged defaults listen on every interface. nginx at `status.<domain>` is the only way in from outside.

#### Scenario: Listeners after a deploy
- **WHEN** the role has converged on a host
- **THEN** `ss -ltn` shows every monitoring port bound to `127.0.0.1` and on no other address
- **AND** none of those ports is reachable from off-host

#### Scenario: Package defaults are overridden
- **WHEN** a package installs or upgrades one of these services
- **THEN** its listen address still comes from the role's `/etc/default/*` file or unit, not from the package default

### Requirement: Alertmanager runs without HA clustering
Alertmanager SHALL be started with `--cluster.listen-address` set to the empty string, so that it opens no HA gossip listener (it otherwise binds `0.0.0.0:9094` on every interface for a cluster of one).

#### Scenario: No gossip port
- **WHEN** Alertmanager is running
- **THEN** nothing listens on port 9094
- **AND** its API reports clustering as disabled

### Requirement: Prometheus comes from a pinned upstream release
The Prometheus server SHALL be installed from the upstream release named by `monitoring.prometheus.version`, verified against the per-architecture sha256 in `monitoring.prometheus.checksums`, unpacked under `/opt` behind a stable `/opt/prometheus` symlink, and run by a unit the role writes. The archive's `prometheus` package SHALL be removed but not purged. `promtool` SHALL be the release's own, linked to `/usr/local/bin/promtool`.

#### Scenario: Converged host
- **GIVEN** the pinned release is already unpacked
- **WHEN** the role runs again
- **THEN** nothing is downloaded and the role reports no change

#### Scenario: Version bump
- **WHEN** `monitoring.prometheus.version` and its checksums are changed
- **THEN** the new release is unpacked beside the old one, the symlink is repointed and Prometheus is restarted

#### Scenario: Unsupported architecture
- **WHEN** the host architecture is neither `x86_64` nor `aarch64`
- **THEN** the run fails instead of fetching a build for another architecture

#### Scenario: Why not the package
- **WHEN** the choice between archive and upstream is revisited
- **THEN** the deciding constraint is that the archive's Prometheus ships no modern web UI, and the trade accepted is that this one binary gets no distro security updates, so the release feed is what has to be watched

### Requirement: Prometheus storage and retention
The Prometheus unit SHALL name `--config.file=/etc/prometheus/prometheus.yml` and `--storage.tsdb.path=/var/lib/prometheus/metrics2` explicitly, so history collected under the old package carries over, and SHALL bound retention by both `retention_time` (90d) and `retention_size` (8GB), whichever is reached first. The unit SHALL run as `prometheus` with systemd hardening and write access only to the data directory.

#### Scenario: Retention
- **WHEN** the TSDB reaches 90 days or 8 GB
- **THEN** Prometheus drops the oldest blocks

### Requirement: Prometheus is served under a route prefix
Prometheus SHALL be started with `--web.external-url=https://<subdomain>.<domain><path>` (path `/prometheus/`), making that path its route prefix for every endpoint. nginx SHALL proxy the prefix without stripping it, the self-scrape job SHALL use `<path>metrics`, and the Grafana datasource URL SHALL include the prefix.

#### Scenario: Datasource with the prefix
- **WHEN** Grafana queries its provisioned datasource
- **THEN** the request goes to `http://127.0.0.1:9090/prometheus/api/v1/...` and returns series, not 404

#### Scenario: Self-scrape
- **WHEN** Prometheus scrapes itself
- **THEN** it scrapes `/prometheus/metrics` and the `prometheus` target is up

### Requirement: Alertmanager stays off the vhost
Alertmanager SHALL NOT be served through the `status.<domain>` vhost and SHALL have no route prefix, so `prometheus.yml` sets no `path_prefix` for it. Silences SHALL be made with `amtool` on the host, because a silence switches monitoring off and must not sit behind one shared web credential.

#### Scenario: Exposing it later
- **WHEN** Alertmanager is ever given a route prefix
- **THEN** `path_prefix` under `alerting.alertmanagers` in `prometheus.yml` has to match it in the same change, or Prometheus posts alerts to a 404 and alerting stops silently

### Requirement: Generated configuration is validated before it is installed
The role SHALL validate every generated file as part of writing it, so that an invalid file is never installed: `promtool check rules` for each rule file, `promtool check config` for `prometheus.yml`, `amtool check-config` for `alertmanager.yml`, `prometheus-blackbox-exporter --config.check` for the blackbox modules, `python3 -m json.tool` for each dashboard, and `nginx -t` after the vhost is written.

#### Scenario: A broken rule file
- **WHEN** a rendered rule file fails `promtool check rules`
- **THEN** the task fails and the file on the host is left as it was

### Requirement: Rules are deployed before the Prometheus configuration
The rule files SHALL be written before `prometheus.yml`, because `promtool check config` resolves the `rule_files` glob and would otherwise validate the configuration against rules not yet on disk.

#### Scenario: First deploy
- **WHEN** the role runs on a host with no rule files
- **THEN** the rule files are written and validated first, and `prometheus.yml` is validated against them afterwards

### Requirement: Rule files and dashboards follow their feature flags
`prometheus.yml` SHALL load rules by the glob `<rules_dir>/*.rules.yml`. The `node`, `monitoring` and `services` rule files SHALL always be deployed; `probes`, `zones`, `spamhaus`, `updates` and `backup` only when the feature that produces their metrics is enabled. When that feature is disabled, the role SHALL delete the `probes`, `zones`, `spamhaus` and `updates` rule files and the `updates` dashboard, so nothing is evaluated over metrics that no longer arrive.

#### Scenario: Collector switched off
- **GIVEN** a host that previously ran the `nsd` textfile collector
- **WHEN** `monitoring.textfile.nsd.enabled` is set to false and the role runs
- **THEN** `zones.rules.yml` is removed and Prometheus is reloaded

#### Scenario: Backup rules
- **WHEN** `monitoring.alerts.backup.enabled` is true
- **THEN** `BackupStale` (no successful backup for 36 h), `BackupMetricsMissing` and `BackupUnverified` (no successful `restic check` for 10 days) are loaded

### Requirement: Alerts are delivered by mail through the local Postfix
Alertmanager SHALL send to `root@<domain>` from `monitoring@<domain>` via `127.0.0.1:25` without requiring TLS, group by `alertname` only, and send a resolved mail for every alert mailed while firing. Timing SHALL be `group_wait` 30s, `group_interval` 5m and `repeat_interval` 24h.

#### Scenario: An alert fires and clears
- **WHEN** a warning fires and later resolves
- **THEN** one `[FIRING]` mail and one `[RESOLVED]` mail reach root's mailbox through Postfix

#### Scenario: Postfix is down
- **WHEN** Postfix is not accepting mail
- **THEN** no alert can be delivered, including one about Postfix, and only the missing Watchdog mail reveals it

### Requirement: An always-firing Watchdog proves the pipeline works
A `Watchdog` alert (`vector(1)`, severity `watchdog`) SHALL fire permanently and be routed to its own receiver with `group_wait` 0s and group and repeat intervals of `watchdog_interval` (24h), never sending a resolved mail, so that a day without a Watchdog mail means scraping, rule evaluation, routing or SMTP has stopped.

#### Scenario: Healthy host
- **WHEN** nothing is wrong
- **THEN** `Watchdog` is the only firing alert and one Watchdog mail arrives per day

#### Scenario: What it cannot cover
- **WHEN** the host is powered off or off the network
- **THEN** nothing is sent at all, and the silence is not detected automatically

### Requirement: No inhibit rules
`alertmanager.yml` SHALL contain no inhibit rules, because critical-suppresses-warning cannot be expressed correctly here (the two disk severities are separate alert names) and a broader match would let one critical silence unrelated warnings.

#### Scenario: Critical and warning together
- **WHEN** a critical and a warning alert fire at the same time
- **THEN** both are mailed

### Requirement: The monitoring pipeline watches itself
Prometheus SHALL scrape itself, Alertmanager and node_exporter, attach `external_labels.host` to every series, and alert on `TargetDown` (`up == 0` for 10m), failed Prometheus or Alertmanager configuration reloads, failing rule evaluations, and failing Alertmanager notifications.

#### Scenario: Notification failures
- **WHEN** Alertmanager fails to send any notification within 15 minutes
- **THEN** `AlertmanagerNotificationsFailing` fires as critical

### Requirement: Host alert rules
The `node` rules SHALL alert on low filesystem space, a filesystem trending towards full, low free inodes, a read-only filesystem, low available memory, high load per CPU, an unsynchronised or offset clock, and any systemd unit in the `failed` state, with thresholds from `monitoring.alerts`. tmpfs is excluded from the filesystem rules.

#### Scenario: Thresholds
- **WHEN** the role defaults are used
- **THEN** space alerts at 10% (warning) and 5% (critical) free, inodes at 10% free, memory at 10% available, 15-minute load at 2.0 per CPU, and clock offset at 0.05 s

#### Scenario: Disk trend
- **GIVEN** a filesystem with less than 30% free
- **WHEN** a `predict_linear` fit over 6h extrapolates it below zero within 4 days
- **THEN** `HostDiskWillFill` fires as a warning

#### Scenario: A failed unit
- **WHEN** any systemd unit stays in the `failed` state for 15 minutes
- **THEN** `SystemdUnitFailed` fires naming the unit

#### Scenario: Systemd collector
- **WHEN** node_exporter starts
- **THEN** it runs with `--collector.systemd` passed explicitly, since the collector is off by default in some packaged releases

### Requirement: Traffic alerts are scoped to the WAN interface
`HostEgressHigh` and `HostIngressHigh` SHALL compare the 15-minute rate on the interface named by `monitoring.alerts.network.interface`, which defaults to `ansible_facts['default_ipv4'].interface` with no fallback, against `egress_mbit` (500) and `ingress_mbit` (800). These thresholds are placeholders until a baseline exists, so a firing SHALL be treated as a question to investigate rather than as a finding.

#### Scenario: Interface fact
- **WHEN** the playbook runs
- **THEN** facts are gathered and the rendered rule names the default route's interface

#### Scenario: Sustained egress
- **WHEN** the WAN interface sends more than 500 Mbit/s averaged over 15 minutes for 5 minutes
- **THEN** `HostEgressHigh` fires as a warning

### Requirement: Service exporters are opt-in per host
Each exporter under `monitoring.exporters` SHALL be installed, configured, scraped and enabled only when its `enabled` flag is set, because an exporter for a service the host does not run is a unit that fails at every boot. nginx, mysqld, postgres, redis and postfix SHALL use the packaged `prometheus-<name>-exporter`; Dovecot and RSpamd SHALL get a scrape job only, as they export metrics themselves.

#### Scenario: Host without Redis
- **WHEN** `monitoring.exporters.redis.enabled` is false
- **THEN** no redis exporter is installed and `prometheus.yml` has no `redis` job

#### Scenario: nginx stub_status
- **WHEN** the nginx exporter is enabled
- **THEN** it reads `http://127.0.0.1:8080/stub_status`, which `roles/http` must serve as `http.stub_status`

### Requirement: The MariaDB exporter authenticates through the unix socket
When the mysqld exporter is enabled the role SHALL create the account `prometheus@localhost` `IDENTIFIED VIA unix_socket` with `PROCESS, BINLOG MONITOR` on `*.*` and `SELECT` on `performance_schema.*` and nothing else, using MariaDB root credentials wired from the `database` role, with `no_log`. The privilege SHALL be spelled `BINLOG MONITOR`, the name MariaDB reports, so the task stays idempotent.

#### Scenario: No password exists
- **WHEN** the exporter connects
- **THEN** it connects as the `prometheus` system user over the socket, and `mysql_up` is 1

#### Scenario: Drift check
- **WHEN** `invoke check-drift` runs on a converged host
- **THEN** the grant task reports no change

### Requirement: RSpamd is scraped with a Password header
The `rspamd` scrape job SHALL authenticate with a `Password` HTTP header via `http_headers`, because the controller rejects basic auth. `prometheus.yml` SHALL be mode 0640 `root:prometheus` since it carries that password.

#### Scenario: Scrape
- **WHEN** the rspamd job is scraped
- **THEN** the target is up rather than answering 401

### Requirement: Service alert rules
The `services` rules SHALL alert on a stopped scrape of any service job (`ServiceExporterDown`, warning, 10m), on `nginx_up`, `mysql_up`, `pg_up`, `redis_up` or `postfix_up` at zero (critical, 5m), on a failed Redis background save, on a Postfix deferred queue above `alerts.services.deferred_queue` (50), and on Dovecot authentication failures above `auth_failures_per_minute` (30). `WireGuardDown` SHALL be rendered only when the wireguard collector is enabled.

#### Scenario: nginx stopped, exporter alive
- **WHEN** nginx stops but its exporter keeps answering
- **THEN** `NginxDown` goes pending and `ServiceExporterDown` stays inactive

#### Scenario: PostgreSQL stopped, exporter alive
- **WHEN** PostgreSQL stops but its exporter keeps answering
- **THEN** the alert on `pg_up` goes pending and `ServiceExporterDown` stays inactive

### Requirement: Textfile collectors run on timers and write atomically
Each collector under `monitoring.textfile` (fail2ban, packetfilter, nsd, wireguard, spamhaus, updates) SHALL run only when enabled, as root from a oneshot service on a systemd timer (`OnBootSec=2min`, its own interval), writing `<name>.prom` in the node_exporter textfile directory via a temporary file renamed into place. After deploying, the role SHALL run a collector whose output is missing or whose script changed.

#### Scenario: Scrape during a run
- **WHEN** node_exporter is scraped while a collector is writing
- **THEN** it reads the previous complete file, never a partial one

#### Scenario: Script updated
- **WHEN** a collector script changes in a deploy
- **THEN** the collector runs once during the deploy, so no stale result is served until the next timer

### Requirement: fail2ban and packet filter collectors
The fail2ban collector SHALL export per-jail counters including `fail2ban_jail_failed_total{jail="sshd"}`, the failed SSH login count. The packetfilter collector SHALL export `firewall_rule_packets_total`/`_bytes_total` for terminal rules only (ACCEPT, DROP, REJECT), so a packet is counted once, plus `firewall_policy_*` counters, separately for IPv4 and IPv6.

#### Scenario: Jump into a user chain
- **WHEN** a packet jumps from `INPUT` into a user chain and is dropped there
- **THEN** it is counted once, on the rule that disposed of it

### Requirement: NSD zone collector and rules
When enabled, the nsd collector SHALL export `nsd_up`, the served serial per zone, each delegated nameserver's reachability and serial, and the SOA's RRSIG expiry when DNSSEC is on, every 15 minutes. A nameserver that does not answer SHALL yield `nsd_zone_secondary_up 0` and no serial. The `zones` rules SHALL alert on `NsdDown`, a secondary on a different serial or unreachable for `propagation_for` (1h), and signatures closer to expiry than `nsd.dnssec.min_signature_days`.

#### Scenario: Secondary behind
- **WHEN** a delegated nameserver serves an older serial than this host for an hour
- **THEN** `NsdZoneNotPropagated` fires for that zone

#### Scenario: DNSSEC off
- **WHEN** `nsd.dnssec.enabled` is false
- **THEN** neither the expiry metric nor `NsdSignaturesExpiringSoon` is rendered

### Requirement: WireGuard collector reads the interface without its private key
When enabled, the wireguard collector SHALL export `wireguard_up` and, per peer labelled with its inventory name, the latest handshake, whether it is recent, and transfer counters, reading `wg show <interface> <field>` and never `wg show all dump`, whose output carries the private key. Only `wireguard_up` SHALL alert; stale peer handshakes SHALL NOT.

#### Scenario: Phone asleep overnight
- **WHEN** a peer has not completed a handshake for hours
- **THEN** no alert fires and the uptime dashboard shows the device as not connected

### Requirement: Spamhaus reputation collector
The spamhaus collector SHALL run only where `monitoring.textfile.spamhaus.enabled` is set and `spam_dqs_key` is non-empty, with the key in its own 0600 file that is removed on any other host. Hourly it SHALL look up `ip_v4` and `ip_v6` in ZEN and AuthBL and each served domain in DBL and ZRD, plus the test records `127.0.0.2` and `dbltest.com`. A failed lookup, including Spamhaus error codes, SHALL emit no `spamhaus_listed`.

#### Scenario: Listed
- **WHEN** an address or domain is listed
- **THEN** `spamhaus_listed` is 1 with `spamhaus_listing_code` saying why, and `SpamhausListed` fires as critical

#### Scenario: Key stops working
- **WHEN** the test records stop answering or lookups fail for 3 hours
- **THEN** `SpamhausChecksFailing` fires; and if the output file is older than 3 hours, `SpamhausCollectorStale` fires

### Requirement: Updates collector reports unapplied security fixes
When enabled, the updates collector SHALL export `apt_upgrades_pending{pocket}` from a lock-free simulated dist-upgrade, `node_reboot_required`, `node_kernel_outdated`, and `security_notice_affected{usn,severity,title}` for every Ubuntu Security Notice that still applies, from Canonical's OVAL feed evaluated locally by `oscap`, with kernel notices evaluated against the running kernel.

#### Scenario: Cost control
- **WHEN** the collector runs and neither the upstream feed, `/var/lib/dpkg/status` nor the running kernel changed
- **THEN** it neither downloads nor evaluates the feed and reuses the previous result

#### Scenario: Evaluation fails
- **WHEN** the OVAL evaluation fails
- **THEN** the cached notices are dropped rather than served as current

#### Scenario: Concurrent runs
- **WHEN** the timer fires while a run is in progress
- **THEN** the second run waits for the run's `flock` rather than reading a half-written result

#### Scenario: Notice exists only with a fix
- **WHEN** a vulnerability has no published fix
- **THEN** no notice exists for it and this collector does not report it

### Requirement: Update alerts wait for the automatic path
The `updates` rules SHALL wait 30h before firing, so that they mean unattended-upgrades did not apply a fix: `SecurityNoticeUnpatched` (critical for critical/high notices, warning otherwise), `UpgradesNotApplied` for `security`/`updates` pockets, `RebootPending`, and `KernelOutdated` only while no reboot is pending. `SecurityNoticesUnknown`, `SecurityFeedStale` (3 days) and `UpdatesCollectorStale` SHALL cover failures that would otherwise read as nothing to patch.

#### Scenario: Fix applied overnight
- **WHEN** a notice is published and unattended-upgrades installs and boots the fix within a day
- **THEN** no alert fires

### Requirement: End-to-end probes through the blackbox exporter
When enabled, the blackbox exporter SHALL probe over IPv4: each `web.public` subdomain crossed with `http.domains` expecting 2xx over TLS, each `web.guarded` subdomain expecting exactly 401 (no redirect), SMTP STARTTLS on 25 and 587, IMAPS on 993, NSD for each zone's SOA in the answer, listed records, and unbound requiring an A record in the answer for a name outside this host's zones. `ProbeFailing` SHALL fire after 5 minutes.

#### Scenario: Basic-auth gate removed
- **WHEN** a guarded name such as `status.<domain>` answers 200
- **THEN** its probe fails, because only 401 is accepted

#### Scenario: Recursion broken
- **WHEN** unbound answers NOERROR with an empty answer section
- **THEN** the recursive probe fails

#### Scenario: Scope of the probes
- **WHEN** a firewall rule blocks 443 from the internet
- **THEN** the probes still pass, because they run on the host and never cross the internet-facing path

### Requirement: Certificate alerts come from served certificates
Certificate alerts SHALL read `probe_ssl_earliest_cert_expiry` from the TLS probes: warning below 14 days, critical below 5 days, and `ServedCertificatesDisagree` when the served expiries differ by more than 24 hours, which means certbot renewed and nginx, Postfix or Dovecot did not reload.

#### Scenario: Deploy hook failed
- **WHEN** certbot renews and Postfix keeps the old certificate in memory
- **THEN** `ServedCertificatesDisagree` fires within the hour after the skew exceeds 24 hours

### Requirement: Grafana runs as a pinned, loopback-only container
Grafana SHALL run with `docker compose` from `monitoring.grafana.image` pinned by tag and multi-arch index digest, `network_mode: host`, `GF_SERVER_HTTP_ADDR=127.0.0.1`, uid 472 owning `/opt/grafana`, `restart: unless-stopped` and `pull: missing`. Sign-up and anonymous access SHALL be off, cookies secure, and analytics, update checks, news, feedback links and plugin preinstall disabled so it makes no outbound calls.

#### Scenario: Bridge networking trap
- **WHEN** someone switches the container to a bridge network with the same bind address
- **THEN** Grafana would bind the container's loopback and be unreachable from nginx, so host networking is required

#### Scenario: First start
- **WHEN** Grafana starts on an empty data directory
- **THEN** `status.<domain>` answers 502 for the minutes its migrations take, which is expected

### Requirement: Grafana secrets stay out of diffs
The Grafana admin password SHALL be written to `<compose_dir>/admin.env`, mode 0600, by a `no_log` task and referenced by `env_file:`, never placed in `compose.yml`. The nginx basic-auth credential SHALL be a separate secret, deployed from the vault-encrypted `files/nginx/monitoring.htpasswd.aes256`, mode 0640 `root:www-data`.

#### Scenario: Drift check
- **WHEN** `invoke check-drift` runs with `--diff`
- **THEN** neither secret appears in the output

### Requirement: Grafana provisioning is owned by the repository
The datasource and dashboards SHALL be provisioned from files mounted read-only, with all six provisioning directories created (`access-control`, `alerting`, `dashboards`, `datasources`, `notifiers`, `plugins`) so Grafana logs no read errors. The datasource uid SHALL be fixed at `monitoring.grafana.datasource_uid` and not editable. Dashboards SHALL be `host`, `security` (Logins, firewall and mail), `uptime`, and `updates` where that collector runs.

#### Scenario: Provisioning change
- **WHEN** a provisioned file or the admin credential changes
- **THEN** the Grafana container is restarted, since it reads them only at startup

### Requirement: Dashboards draw only series that exist
Dashboard panels SHALL graph rates of counters, filter firewall refusals on `policy!="ACCEPT"` with accepted traffic on its own panel, exclude probe jobs from scrape panels by `job!~"probe.*"`, and render panels for self-reporting exporters, probes and VPN peers only when their inventory flags are on. The uptime dashboard SHALL state that its percentages are availability over the range, not process runtime.

#### Scenario: Prometheus was down
- **WHEN** the selected range includes a period with no samples
- **THEN** the uptime percentages read it as a gap, not as downtime

### Requirement: The status vhost
nginx SHALL serve `<subdomain>.<domain>` for every entry in `http.domains` over TLS on IPv4 and IPv6, with Grafana at `/` and Prometheus at its path, both behind the same basic auth. It SHALL clear the `Authorization` header before proxying, proxy WebSocket upgrades to Grafana, and declare the security headers once at server level with a CSP adding `'unsafe-eval'` and `blob:` workers, without including `conf-server/security.conf`, so exactly one CSP is sent.

#### Scenario: Browser login
- **WHEN** a browser authenticates at `status.<domain>`
- **THEN** Grafana receives no `Authorization` header and shows its own login instead of re-prompting in a loop

#### Scenario: Unauthenticated request
- **WHEN** a request without credentials arrives
- **THEN** nginx answers 401

#### Scenario: Dot files
- **WHEN** a request asks for `/.env`
- **THEN** it is denied, as `security.conf` would have done

### Requirement: The superseded status vhost is removed
The role SHALL delete `/etc/nginx/sites-available/status.conf` and its `sites-enabled` link, because `roles/http` never removes a vhost dropped from `http.sites`, and a duplicate `server_name` passes `nginx -t` while whichever file loaded first wins. `status` SHALL NOT be listed in `http.sites`.

#### Scenario: Host upgraded from the placeholder
- **GIVEN** an old `status.conf` from `http.sites`
- **WHEN** the role runs
- **THEN** both files are gone and nginx is reloaded

### Requirement: Reload for configuration, restart for flags
Changes to `prometheus.yml`, rule files, `alertmanager.yml` or the blackbox modules SHALL trigger a reload (SIGHUP); changes to the Prometheus unit or any `/etc/default/*` argument file SHALL trigger a restart, because flags are read only at startup.

#### Scenario: Rule change
- **WHEN** only a rule file changes
- **THEN** Prometheus is reloaded, not restarted

### Requirement: The PostgreSQL exporter authenticates by peer over the socket
When the postgres exporter is enabled the role SHALL create the PostgreSQL role `prometheus` with `LOGIN`, membership in `pg_monitor` and nothing else, and the exporter SHALL connect over `/var/run/postgresql` as the system user `prometheus` through `peer`, so no password exists to store or rotate. It SHALL listen on `127.0.0.1` (port 9187).

#### Scenario: No password exists
- **WHEN** the exporter connects
- **THEN** it connects as the `prometheus` system user over the socket, and `pg_up` is 1

#### Scenario: Drift check
- **WHEN** `invoke check-drift` runs on a converged host
- **THEN** the role task reports no change

### Requirement: Forgejo is scraped with its metrics token
When `monitoring.exporters.forgejo.enabled` is set, `prometheus.yml` SHALL have a `forgejo` job that scrapes `http://127.0.0.1:<forgejo.http_port>/metrics` with the bearer token from `forgejo.metrics.token`, read from a file mode `0640` readable by Prometheus and not written into `prometheus.yml` itself. A stopped scrape SHALL raise `ServiceExporterDown` like every other service job.

#### Scenario: Forgejo stops
- **WHEN** the Forgejo service stops
- **THEN** the `forgejo` target goes down and `ServiceExporterDown` fires after 10 minutes

#### Scenario: Host without Forgejo
- **WHEN** `monitoring.exporters.forgejo.enabled` is false
- **THEN** `prometheus.yml` has no `forgejo` job

#### Scenario: Token not in the configuration
- **WHEN** `prometheus.yml` is read
- **THEN** it references the token file and does not contain the token
