# http Specification

## Purpose

Run nginx with PHP-FPM as the host's web front: one Let's Encrypt certificate for every served name, hardened TLS and security headers, a catch-all that answers nothing for unknown names, and the static vhosts. Application roles (cloud, spam, monitoring and others) add their own vhosts on this base. The TLS key-exchange groups are specified by the `post-quantum-key-exchange` capability.

## Requirements

### Requirement: Packages
The role SHALL install nginx, certbot, php-fpm, php-cli, apache2-utils and openssl without recommends.

#### Scenario: Fresh host
- **WHEN** the http role runs on a host with a fresh apt cache
- **THEN** nginx, certbot, php-fpm, php-cli, apache2-utils and openssl are installed

### Requirement: PHP version detected at run time
The role SHALL detect the installed PHP major.minor version with `php` at run time, also in check mode, and use it for the php-fpm service name and the `php_default` upstream socket (`/run/php/php<version>-fpm.sock`), so a release upgrade that changes PHP needs no repository change.

#### Scenario: PHP version changes after a release upgrade
- **GIVEN** the release upgrade replaced PHP 8.3 with 8.5
- **WHEN** the http role runs
- **THEN** the upstream points at `php8.5-fpm.sock` and the `php8.5-fpm` service is the one managed

#### Scenario: Drift check
- **WHEN** `invoke check-drift` runs the http playbook
- **THEN** the PHP version is known and php-fpm tasks report drift instead of failing on an empty service name

### Requirement: Configuration layout
The role SHALL manage `/etc/nginx/nginx.conf` and create `conf-server`, `sites-available`, `sites-enabled`, `locations-available` and `locations-enabled` under `/etc/nginx`; nginx SHALL load `conf.d/*.conf` and `sites-enabled/*.conf`. The packaged default site SHALL be removed.

#### Scenario: Packaged default site
- **GIVEN** the nginx package installed `sites-enabled/default`
- **WHEN** the http role runs
- **THEN** that file and `conf.d/default.conf` are absent

### Requirement: Both address families
Every listener the role writes for a served name SHALL listen on IPv4 and IPv6.

#### Scenario: IPv6 client
- **WHEN** a client connects to port 80 or 443 over IPv6
- **THEN** nginx answers exactly as it does over IPv4

### Requirement: TLS protocol and cipher policy
nginx SHALL offer only TLS 1.2 and 1.3, prefer the server's cipher order, offer only ECDHE key exchange with AES-GCM or ChaCha20-Poly1305 for TLS 1.2, disable session tickets, use a 4096-bit DH parameter file generated once on the host, and not reveal its version (`server_tokens off`).

#### Scenario: TLS 1.1 client
- **WHEN** a client offers at most TLS 1.1
- **THEN** the handshake fails

#### Scenario: DH parameters
- **GIVEN** `/etc/nginx/dhparam.pem` already exists
- **WHEN** the role runs
- **THEN** the file is not regenerated

### Requirement: No OCSP stapling
nginx SHALL NOT configure OCSP stapling, since Let's Encrypt certificates carry no OCSP responder; it SHALL use the local resolver (`127.0.0.1`, `[::1]`) for names it resolves at run time.

#### Scenario: Stapling probe
- **WHEN** `openssl s_client -status` connects to a served name
- **THEN** no OCSP response is sent and no stapling directive exists in the configuration

### Requirement: Security headers
Every TLS vhost that includes `conf-server/security.conf` SHALL send, on every status code, `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer-when-downgrade`, the Content-Security-Policy, `Permissions-Policy: interest-cohort=()` and HSTS, and SHALL NOT send `X-XSS-Protection`. Dotfiles other than `/.well-known/` SHALL be denied.

#### Scenario: Response headers
- **WHEN** a client requests any path on a static vhost
- **THEN** the response carries the five headers above and no `X-XSS-Protection`

#### Scenario: Dotfile probe
- **WHEN** a client requests `/.git/config`
- **THEN** access is denied

### Requirement: Same-origin Content-Security-Policy
The shared CSP SHALL restrict every source to this origin (`default-src 'self'`, plus `data:` for images and fonts, `frame-ancestors`, `base-uri` and `form-action` all `'self'`) and SHALL permit `'unsafe-inline'` for script and style only, because the RSpamd web UI at `spam.<domain>` includes the same file and needs them.

#### Scenario: Third-party script
- **WHEN** a page served with the shared CSP loads a script from another origin
- **THEN** the browser blocks it

### Requirement: HSTS without preload
HSTS SHALL be `max-age=31536000; includeSubDomains`, byte-identical in every place that sends it, and SHALL NOT carry the `preload` token, which is the consent signal for the browser preload list and takes months to undo. Adding `preload` requires changing every copy at once.

#### Scenario: Consistent header
- **WHEN** any TLS vhost on the host answers
- **THEN** its `Strict-Transport-Security` header is exactly `max-age=31536000; includeSubDomains`

### Requirement: Header sets repeated where a block adds a header
Any `location` or other block that declares its own `add_header` SHALL repeat the complete security header set, HSTS included, because nginx drops every inherited `add_header` as soon as a block declares one; `nginx -t` does not detect the omission.

#### Scenario: Location adding a cache header
- **GIVEN** a location in an application vhost adds `Cache-Control`
- **WHEN** a client requests a path in that location
- **THEN** the response still carries every security header and HSTS

### Requirement: Catch-all for unknown names
`sites-enabled/default_server.conf` SHALL be the `default_server` on both ports. Port 80 SHALL serve `/.well-known/acme-challenge/` from the webroot for any name and close every other request with 444. Port 443 SHALL refuse the handshake with `ssl_reject_handshake`, so no certificate is presented for an unknown name and the catch-all needs no certificate to start.

#### Scenario: Unknown Host on HTTPS
- **WHEN** a client opens TLS to the host with an SNI name the host does not serve
- **THEN** the handshake is rejected

#### Scenario: Unknown Host on HTTP
- **WHEN** a client requests `/` on port 80 with an unknown `Host`
- **THEN** nginx closes the connection without a response

#### Scenario: Host FQDN
- **WHEN** a client opens TLS with SNI `carcosa.drehtuer.net`, which is on the certificate but declared by no vhost
- **THEN** the handshake is rejected

### Requirement: HTTP to HTTPS redirect
The port-80 redirect vhost SHALL declare exactly the certificate's names (not `_`), serve the ACME challenge directly from the webroot, and redirect every other request with 301 to `https://$host$request_uri`.

#### Scenario: Plain HTTP request
- **WHEN** a client requests `http://www.drehtuer.net/page`
- **THEN** it receives a 301 to `https://www.drehtuer.net/page`

#### Scenario: ACME challenge
- **WHEN** a request for `/.well-known/acme-challenge/<token>` arrives on port 80 for a served name
- **THEN** the token file is served without a redirect

### Requirement: One SAN certificate
The role SHALL obtain one certificate for the name set defined by the `served-domains` capability (host FQDN, every domain in `http.domains`, every `http.letsencrypt.subdomains` entry under each) as an explicit SAN list rather than a wildcard, which would need DNS-01. Its lineage SHALL be pinned to `http.letsencrypt.cert_name` (the FQDN), the path under `/etc/letsencrypt/live/` that other roles read. Keys are ECDSA P-384 with webroot validation.

#### Scenario: Lineage
- **WHEN** `certbot certificates` is run on the host
- **THEN** exactly one lineage is listed, named after the FQDN, covering every configured name

### Requirement: Issuance driven by the names on the certificate
The role SHALL read the SANs of the existing certificate with `openssl` (also in check mode) and run `certbot certonly --expand` only when no certificate exists or its names differ from the required set; it SHALL NOT use the mere existence of the lineage as the guard.

#### Scenario: Subdomain added
- **GIVEN** a certificate exists and a subdomain is added to `http.letsencrypt.subdomains`
- **WHEN** the role runs
- **THEN** certbot expands the certificate to include the new names

#### Scenario: Names unchanged
- **GIVEN** the certificate already covers exactly the required names
- **WHEN** the role runs
- **THEN** certbot is not invoked

### Requirement: Renewal and reload
Renewal SHALL be scheduled by `certbot.timer`, enabled and started by the role, and a deploy hook in `/etc/letsencrypt/renewal-hooks/deploy/` SHALL reload nginx, postfix and dovecot, each only if active, after a certificate is actually renewed.

#### Scenario: Certificate renewed
- **WHEN** certbot renews the certificate
- **THEN** every active one of nginx, postfix and dovecot is reloaded and serves the new certificate

### Requirement: Certificate bootstrap order
On a host with no certificate the role SHALL write and enable the redirect vhost and the catch-all, validate with `nginx -t`, and start nginx before running certbot, and SHALL write the TLS vhosts only afterwards, so nginx can serve the challenge without a certificate and never has to load a vhost whose certificate does not exist.

#### Scenario: Fresh host
- **GIVEN** a host with no certificate and DNS pointing at it
- **WHEN** the http role runs for the first time
- **THEN** nginx starts, certbot obtains the certificate, and the TLS vhosts are enabled in the same run

### Requirement: Configuration validated at the end
The role SHALL run `nginx -t` after enabling the vhosts and fail the run if it fails, because nginx keeps serving the old configuration on a failed reload but would not come back after a restart.

#### Scenario: Broken vhost
- **WHEN** a rendered vhost has a syntax error
- **THEN** the role fails at the validation step

### Requirement: Static vhosts from http.sites
The role SHALL render each entry of `http.sites` from one template to `sites-available/<name>.conf` and enable it in `sites-enabled`; `server_name` SHALL be the cross product of `http.domains` and the site's `subdomains` (`""` meaning the domain itself). Each includes the shared TLS, security and general snippets, optionally `locations-enabled/*.conf` (`include_locations`), and passes `.php` to `php_default`.

#### Scenario: Two domains
- **GIVEN** `http.domains` is `drehtuer.net, drehtuer.de` and a site lists `""` and `www`
- **WHEN** the site is rendered
- **THEN** its `server_name` is `drehtuer.net www.drehtuer.net drehtuer.de www.drehtuer.de`

### Requirement: Missing files are 404
Static vhosts SHALL answer 404 for a path that does not exist, so scanners are not told a probed path exists and the `nginx-404` fail2ban jail can count probes. `http.sites[].spa_fallback` SHALL restore an `/index.html` fallback for a site that routes in the browser; no site sets it.

#### Scenario: Probe for a sensitive path
- **WHEN** a client requests `/wp-config.php.bak` on a static vhost
- **THEN** the response is 404

### Requirement: Application vhosts outside http.sites
Roles that bring their own application (cloud, spam, fail2ban_ui, monitoring, valheim, analytics) SHALL add their own vhost files rather than appearing in `http.sites`, building `server_name` over `http.domains` the same way, and every subdomain they serve SHALL be listed in `http.letsencrypt.subdomains`.

#### Scenario: Application subdomain
- **WHEN** an application role serves `<sub>.<domain>`
- **THEN** `<sub>` is in `http.letsencrypt.subdomains`, so the vhost is served with a matching certificate

### Requirement: Shared WebSocket upgrade map
The role SHALL own the `$http_upgrade` to `$connection_upgrade` map in `conf.d/websocket_upgrade_map.conf` (`upgrade` by default, `close` without an Upgrade header); consumer roles SHALL use `$connection_upgrade` and SHALL NOT define the map, since defining it twice stops nginx from starting.

#### Scenario: Ordinary request through a proxy vhost
- **WHEN** a request without an `Upgrade` header passes through a proxy vhost using the map
- **THEN** the upstream receives `Connection: close`

### Requirement: Loopback status page
When `http.stub_status.enabled` is true the role SHALL serve nginx's `stub_status` on `listen_address:port` (`127.0.0.1:8080`) at `path`, in its own `conf.d` server without access logging and returning 404 for any other path; when false the file SHALL be removed.

#### Scenario: Off-host request
- **WHEN** a client off the host connects to port 8080
- **THEN** there is no listener for it

#### Scenario: Disabled
- **GIVEN** `http.stub_status.enabled` is false
- **WHEN** the role runs
- **THEN** `/etc/nginx/conf.d/stub_status.conf` does not exist

### Requirement: Catch-all on the tunnel addresses
When `dns.vpn.local_names` lists any name, `sites-enabled/default_server.conf` SHALL also be the `default_server` for port 443 on the tunnel addresses (`dns.vpn.server.ip4` and `ip6`), with `ssl_reject_handshake` and without the `bind` parameter. A connection to a tunnel address is matched only against the servers that listen on that address, so without it the first tunnel vhost would answer every other name there with the shared certificate.

#### Scenario: Unknown name over the tunnel
- **WHEN** a WireGuard peer opens TLS to `10.7.0.1` with an SNI no tunnel vhost declares, or with none
- **THEN** the handshake is rejected

#### Scenario: Tunnel name over the tunnel
- **WHEN** a WireGuard peer opens TLS to `10.7.0.1` with SNI `git.<domain>`
- **THEN** it reaches the Forgejo vhost
