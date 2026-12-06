## Context

The Nextcloud pool is configured by `roles/cloud` (`pm = dynamic`, `pm.max_children` from `cloud.php.pool`). php-fpm serves its status page through FastCGI only, so something has to speak FastCGI to the pool socket to read it. Everything `roles/monitoring` scrapes binds loopback and is opened in no firewall.

## Goals / Non-Goals

**Goals:** know when the pool is saturated (requests queueing, `max children reached`), not just when it is dead.

**Non-Goals:** per-request profiling; slow-log analysis.

## Decisions (open — pick one)

1. **Unpackaged exporter** (e.g. `hipages/php-fpm_exporter`), pinned by version and sha256 per architecture the way `monitoring.prometheus` is, run under a unit the role writes. Richest metrics; breaks the install-from-the-archive stance a second time and adds a binary that gets no distro security updates.
2. **Textfile collector** reading the status page with `cgi-fcgi` (package `libfcgi-bin`, in the archive) on a timer, writing `php_fpm_*` gauges into node_exporter's textfile directory. Fits the existing collector pattern (fail2ban, packet filter, nsd) and stays in the archive; coarser (timer interval, not scrape interval) and one more script to maintain.
3. **Expose the status page through nginx on the loopback `stub_status` listener** and scrape it with the blackbox exporter as a probe. Proves the pool answers but yields no saturation numbers; little gain over the existing `cloud.<domain>` probe.
4. **Do without, and say so.** The `cloud.<domain>` HTTPS probe already catches a dead pool. Record the choice as a `SHALL NOT` in the monitoring spec.

Leaning: option 2, for staying in the archive and matching an existing pattern.

## Risks / Trade-offs

- `pm.status_path` must not become reachable from a served vhost; it has to be served only on the pool socket or a loopback listener.
- A status path on the pool changes `roles/cloud`, another capability; coordinate the change there.
