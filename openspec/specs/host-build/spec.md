# host-build Specification

## Purpose

Defines how a host is built from the repository: one playbook per role, the staged `playbooks/site.yml` that runs them in an order that works on an empty host, the guarded `invoke run-playbook` entry point, and the ordering constraints between roles.

## Requirements

### Requirement: One playbook per role
Each role that configures the host SHALL have exactly one playbook, `playbooks/<role>.yml`, which applies that role tagged with its own name and then the `deploy_stamp` role under the same tag, so that a component that failed to deploy is never recorded as deployed. `playbooks/upgrade.yml` is the exception: it applies `upgrade` alone, with no stamp.

#### Scenario: Running one role
- **WHEN** `invoke run-playbook --playbook=playbooks/sshd.yml --hosts=carcosa` runs
- **THEN** only the `sshd` role is applied, followed by its deploy stamp

#### Scenario: A role fails
- **WHEN** a role's tasks fail part-way
- **THEN** its `deploy_stamp` run does not happen and the previous stamp stays in place

### Requirement: Staged umbrella playbook
`playbooks/site.yml` SHALL build a whole host by importing six stage playbooks in this order: `site-base`, `site-platform`, `site-web`, `site-mail`, `site-security`, `site-ops`. Each stage SHALL be runnable on its own, and each stage boundary SHALL correspond to an ordering constraint between roles.

#### Scenario: Full build
- **WHEN** `invoke run-playbook --playbook=playbooks/site.yml --hosts=<host>` runs against a host with nothing on it
- **THEN** every role of the serving infrastructure is applied in dependency order

#### Scenario: Re-running one stage
- **WHEN** only the web stack has changed
- **THEN** `playbooks/site-web.yml` can be run alone with the same `invoke run-playbook` call

### Requirement: Tags select across the whole run
Every role SHALL carry its own name as a tag in its playbook, so `--tags` passed to `site.yml` selects those roles across all stages.

#### Scenario: Two roles through the umbrella
- **WHEN** `invoke run-playbook --playbook=playbooks/site.yml --hosts=carcosa --tags=http,cloud` runs
- **THEN** only the `http` and `cloud` roles (and their deploy stamps) execute

### Requirement: Opt-in roles stay out of the umbrella
`upgrade` and `valheim` SHALL NOT be imported by `playbooks/site.yml`: `upgrade` performs an OS release upgrade and reboots, and `valheim` runs a game whose first run costs large downloads a rebuild has no reason to wait for.

#### Scenario: Rebuilding a host
- **WHEN** `site.yml` runs
- **THEN** no release upgrade is attempted and no game server is installed

### Requirement: Disruptive playbooks need an explicit opt-in tag
A playbook that is disruptive, long-running or unsafe as a side effect SHALL be tagged `never` plus one specific opt-in tag, and SHALL NOT also carry a generic tag such as its role name. `playbooks/upgrade.yml` is tagged `never` and `release-upgrade` only.

#### Scenario: Untagged run
- **WHEN** `playbooks/upgrade.yml` runs without tags, or with `--tags all` or `--tags upgrade`
- **THEN** none of its tasks execute

#### Scenario: Explicit opt-in
- **WHEN** it runs with `--tags release-upgrade`
- **THEN** the release upgrade is performed

### Requirement: Playbook targets and the --hosts guard
Every playbook SHALL target `hosts: all`, and `invoke run-playbook` SHALL refuse to run without `--hosts`, so that no run defaults to both the production and the test hosts. `--hosts` accepts a group (`production`, `testlab`, `testlab_vm`, `testlab_metal`) or a host name and is passed to Ansible as `--limit`.

#### Scenario: Missing --hosts
- **WHEN** `invoke run-playbook --playbook=playbooks/http.yml` runs without `--hosts`
- **THEN** it exits non-zero with a message naming the groups, and no playbook is started

#### Scenario: Narrowed run
- **WHEN** it runs with `--hosts=testlab_vm`
- **THEN** `ansible-playbook` is invoked with `--limit 'testlab_vm'` and `--become`

### Requirement: Individual playbooks state their prerequisites
Each individual playbook with an ordering prerequisite SHALL state it in its header comment. Nothing asserts the ordering at run time, so running playbooks individually on a fresh host SHALL follow the order of `site.yml`.

#### Scenario: Reading a playbook
- **WHEN** an operator opens `playbooks/http.yml`
- **THEN** its header says that `playbooks/apt.yml` must have run first on a fresh host

### Requirement: apt runs before any package-installing role
`apt` SHALL run second in `site-base`, behind `system` only, because it is the only role that refreshes the package cache for the others and a package-installing role run first fails with "No package matching ... is available". `pro` SHALL run directly after `apt`, so every later role sees the ESM package origins.

#### Scenario: Fresh host
- **WHEN** `site.yml` runs on a host whose apt cache is empty
- **THEN** the cache is refreshed by `apt` before any other role installs a package

### Requirement: The packet filter closes the host before services open ports
`firewall` SHALL run in `site-base`, before any service role opens a port. It restarts Docker and fail2ban only where they are present, so running before either exists is safe.

#### Scenario: Base stage on a fresh host
- **WHEN** `site-base.yml` completes
- **THEN** the packet filter is in place before `site-platform.yml` installs Docker or any listening service

### Requirement: The resolver precedes the spam filter
`dns` SHALL run before `spam`, because RSpamd's resolver is `127.0.0.1`; without unbound every DNS-based check (SPF, DKIM, DMARC, RBLs) silently returns nothing and no error is logged. `dns` is in `site-platform`, which precedes `site-mail`.

#### Scenario: Mail stack on a fresh host
- **WHEN** `spam` is deployed
- **THEN** unbound is already answering on loopback

### Requirement: The database precedes Nextcloud and the backup
`database` SHALL run before `cloud`, because Nextcloud's file locking uses the shared Redis and an unreachable Redis makes Nextcloud return errors rather than degrade, and because Nextcloud's database lives in the shared PostgreSQL; and before `backup`, which dumps what PostgreSQL holds.

#### Scenario: Ordering in site.yml
- **WHEN** `site.yml` runs
- **THEN** `database` (in `site-platform`) completes before `cloud` (in `site-web`) and `backup` (in `site-ops`)

### Requirement: Docker precedes its consumers
`docker` SHALL run before every role that runs containers — `fail2ban_ui`, the Grafana half of `monitoring`, and `valheim` — and is placed in `site-platform` for that reason.

#### Scenario: fail2ban UI on a fresh host
- **WHEN** `fail2ban_ui` is deployed
- **THEN** the Docker engine and Compose v2 are already installed

### Requirement: nginx and its certificate come first in the web stack
`http` SHALL run first in `site-web` and before every role that serves a vhost through nginx (`cloud`, `analytics`, `spam`, `fail2ban_ui`, `monitoring`, `valheim`). Each such role's subdomain SHALL appear in `http.letsencrypt.subdomains`; nothing enforces that pairing, and a missing entry serves the vhost with a certificate that does not cover it.

#### Scenario: A vhost role's subdomain is missing from the certificate list
- **WHEN** `fail2ban_ui.subdomain` is not in `http.letsencrypt.subdomains`
- **THEN** the playbook succeeds but the vhost presents a certificate that does not name it

### Requirement: Mail stack order
Within `site-mail`, `mail` SHALL run before `imap`, since Postfix hands delivery to Dovecot over LMTP, and `spam` SHALL run last, since RSpamd is wired in as a milter both are already configured to use.

#### Scenario: Mail stage
- **WHEN** `site-mail.yml` runs
- **THEN** the roles run in the order `mail`, `imap`, `spam`

### Requirement: fail2ban follows the roles that create its log files
`fail2ban` SHALL run after both `http` and `imap`. fail2ban refuses to start when any jail's log file is missing, and its file-based jails watch `/var/log/nginx/error.log` and `/var/log/nginx/access.log` (created by `http`) and `/var/log/dovecot.log` (created because `imap` sets Dovecot's `log_path`). It is therefore in `site-security`, after `site-web` and `site-mail`.

#### Scenario: Out of order
- **WHEN** `fail2ban` is deployed before nginx or Dovecot has created its log
- **THEN** the service fails with "Have not found any log file for <jail> jail" and stays dead until restarted after those roles have run

### Requirement: fail2ban UI comes last in the security stage
`fail2ban_ui` SHALL run after `docker`, `fail2ban` (whose control socket it fronts) and `http` (nginx plus a certificate covering its subdomain).

#### Scenario: Security stage
- **WHEN** `site-security.yml` runs
- **THEN** `fail2ban` runs before `fail2ban_ui`

### Requirement: Monitoring needs the mail stack to deliver alerts
`monitoring` SHALL run after `docker` and `http` (for Grafana) and after `mail`, because Alertmanager delivers through Postfix on `127.0.0.1:25`; without Postfix alerts are generated, queued and retried but never sent, and the only symptom is a Watchdog mail that does not arrive. `backup` SHALL run after `monitoring`, so its first run is visible through node_exporter's textfile directory.

#### Scenario: Ops stage
- **WHEN** `site-ops.yml` runs
- **THEN** the mail stack is already deployed and `monitoring` runs before `backup`

### Requirement: A new certificate name is published before http reissues
A role that adds a new name to the certificate (such as `analytics` with `weblog`) SHALL be deployed in this order: `playbooks/nsd.yml` publishing the name for every served domain, confirmation that it resolves through the public secondaries, `playbooks/http.yml` to reissue the certificate, then the role's own playbook.

#### Scenario: Adding the weblog vhost
- **WHEN** `weblog` is introduced
- **THEN** `weblog.drehtuer.net` and `weblog.drehtuer.de` resolve before `http.yml` runs, and `analytics.yml` runs last

### Requirement: Lab hosts get seeded certificates before the web stage
On a host the internet cannot reach, a certificate covering exactly the names the `http` role computes SHALL be installed (`lab.sh seed-certs`) before `site-web.yml` runs, so the role's name comparison finds nothing to do and certbot is never contacted. It SHALL be signed by a CA the host itself trusts, because Nextcloud's push daemon refuses a self-signed one.

#### Scenario: Building a lab guest
- **WHEN** a pristine lab guest is built with `site.yml`
- **THEN** `seed-certs` has run first and `http` does not attempt a Let's Encrypt request

#### Scenario: Client Push on a lab guest
- **WHEN** `cloud` runs on a guest whose certificate came from `seed-certs`
- **THEN** the push self-test verifies the certificate and passes
