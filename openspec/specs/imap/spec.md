# imap Specification

## Purpose

Dovecot as the mailbox server: IMAP for clients, LMTP delivery and SASL authentication for Postfix, delivery-time spam filing and folder-based RSpamd training through Sieve, self-service filters over ManageSieve, and a tool for importing a Maildir from another server.

## Requirements

### Requirement: Dovecot services and packages
The role SHALL install `dovecot-core`, `dovecot-imapd`, `dovecot-lmtpd`, `dovecot-sieve` and `dovecot-managesieved` (without recommends), plus `curl` for the learn scripts and `rsync` for `maildir-import`, and SHALL run Dovecot with the protocols `imap` and `lmtp`, adding `sieve` when ManageSieve is enabled. All listeners SHALL bind `*, ::` so both address families are served.

#### Scenario: Fresh install
- **WHEN** the role runs on a host without Dovecot
- **THEN** the packages are installed, the service is enabled and restarted
- **AND** `doveconf -n protocols` reports `imap lmtp sieve` with ManageSieve enabled

### Requirement: IMAP only over implicit TLS on 993
Dovecot SHALL offer IMAP on port 993 with TLS from the first byte, using the host's Let's Encrypt certificate from `imap.conf.ssl.cert`/`imap.conf.ssl.key` (the `/etc/letsencrypt/live/<hostname_fqdn>/` lineage), TLS 1.2 as the minimum protocol, the role's restricted cipher list, and server cipher preference.

#### Scenario: Client connects to 993
- **WHEN** a client connects to port 993
- **THEN** a TLS handshake with at least TLS 1.2 is required before any IMAP exchange

### Requirement: No cleartext authentication
Dovecot SHALL refuse credentials on a connection that is not encrypted (`auth_allow_cleartext = no` on 2.4, `disable_plaintext_auth = yes` on 2.3), and SHALL offer only the `plain` and `login` mechanisms.

#### Scenario: Credentials before STARTTLS
- **WHEN** a ManageSieve client tries to authenticate before STARTTLS
- **THEN** Dovecot refuses the credentials

### Requirement: System accounts through PAM
Accounts SHALL be the host's system users: `passdb` is PAM and `userdb` is passwd. The role SHALL NOT maintain a separate mail user database.

#### Scenario: Login
- **WHEN** a client logs in with a system account's name and password
- **THEN** Dovecot verifies it through PAM and resolves home and uid from passwd

### Requirement: Domainless usernames
Dovecot SHALL strip the domain from every authentication request (`auth_username_format = %n`, or `%{user | username}` on 2.4), for logins and for LMTP recipient lookups alike, so one account has one inbox whichever served domain mail is addressed to. The domain is discarded, not checked; which domains reach LMTP is decided by the `mail` role.

#### Scenario: Same account under every domain
- **WHEN** a client logs in as `user`, `user@drehtuer.net` or `user@drehtuer.de`
- **THEN** all three authenticate as the same account and open the same INBOX

#### Scenario: Foreign domain in the login
- **WHEN** a client logs in as `user@anything.example` with the right password
- **THEN** it authenticates as `user`, because the domain part is discarded

### Requirement: Postfix integration sockets
Dovecot SHALL provide the LMTP delivery socket at `/var/spool/postfix/private/dovecot-lmtp` (mode 0600, owner `postfix`) and the SASL authentication socket Postfix delegates to at `/var/spool/postfix/private/auth` (mode 0660, owner `postfix`), and SHALL use `postmaster@<domain>` as the LMTP postmaster address.

#### Scenario: Postfix hands over a message
- **WHEN** Postfix delivers to `dovecot-lmtp`
- **THEN** Dovecot accepts it over the socket and stores it in the recipient's Maildir

#### Scenario: SMTP-AUTH
- **WHEN** a client authenticates on Postfix's submission port
- **THEN** Postfix checks the credentials through Dovecot's `private/auth` socket

### Requirement: Maildir storage and mailboxes
Mail SHALL be stored as Maildir under `imap.conf.maildir` (default `~/.mail`). The inbox namespace SHALL define `Drafts`, `Sent`, `Sent Messages`, `Archive`, `Spam`, `TrainSpam` and `Trash` with their special-use flags (`Spam` as `\Junk`), and SHALL auto-subscribe `Spam` and `TrainSpam`.

#### Scenario: New account
- **WHEN** an account logs in for the first time
- **THEN** `Spam` and `TrainSpam` exist and are subscribed

### Requirement: Spam filed at delivery
A global Sieve script SHALL run before any user script on every LMTP delivery and SHALL file a message carrying the header `X-Spam: Yes` (added by RSpamd at its add-header threshold) into `Spam`, creating the mailbox if needed, and stop further filing.

#### Scenario: Spam arrives
- **WHEN** a message with `X-Spam: Yes` is delivered
- **THEN** it lands in the recipient's `Spam` mailbox rather than the inbox, whatever the user's own script says

### Requirement: Training through TrainSpam
Training SHALL use the separate `TrainSpam` mailbox, not `Spam`, so automatic filing is never taken as a training signal. An IMAP copy or move into `TrainSpam` SHALL teach RSpamd spam (`learnspam`, and `fuzzyadd` with `spam.fuzzy_flag`, weight 10); one out of it to any mailbox SHALL teach ham (`learnham`, and `fuzzydel`). `imap_sieve` SHALL be loaded in the `protocol imap` block, without which these rules are silently inert.

#### Scenario: Move into TrainSpam
- **WHEN** a user moves a message into `TrainSpam`
- **THEN** RSpamd's controller receives `learnspam` and `fuzzyadd` for it

#### Scenario: Move out of TrainSpam
- **WHEN** a user moves a message from `TrainSpam` to the inbox
- **THEN** RSpamd receives `learnham` and `fuzzydel`, undoing both halves

#### Scenario: Automatic filing
- **WHEN** the delivery script files a message into `Spam`
- **THEN** nothing is learned

### Requirement: Learn scripts authenticate and fail independently
The learn scripts SHALL send RSpamd's controller password in a `Password` header to `127.0.0.1:<spam.http_port>`, SHALL be installed `root:dovecot` mode 0750 because they embed that password, SHALL buffer the message in a 0600 temporary file, and SHALL attempt both of their requests regardless of the other's result, exiting non-zero if either fails.

#### Scenario: Message already learned
- **GIVEN** RSpamd refuses `learnspam` because the message was learned before
- **WHEN** the message is moved into `TrainSpam` again
- **THEN** `fuzzyadd` is still sent and the script exits non-zero so Dovecot logs the failure

### Requirement: Pipe extension reserved for the role's scripts
On Dovecot 2.4, `vnd.dovecot.pipe` SHALL be a global extension only, so scripts users upload over ManageSieve cannot call the pipe and only the role's own scripts in `/etc/dovecot/sieve` can. Pipe programs SHALL be looked up only in `/etc/dovecot/sieve-pipe`.

#### Scenario: User script uses the pipe
- **GIVEN** a host on Dovecot 2.4
- **WHEN** a user uploads a script that requires `vnd.dovecot.pipe`
- **THEN** the script is rejected as using an unknown capability

### Requirement: Global scripts outside user reach
The role's Sieve scripts SHALL live in `/etc/dovecot/sieve` (owned by root), apart from the user's own storage, and SHALL run before the user's script, so nothing a user saves can disable spam filing or training.

#### Scenario: User replaces their script
- **WHEN** a user activates an empty personal script over ManageSieve
- **THEN** spam is still filed into `Spam` and `TrainSpam` still trains RSpamd

### Requirement: Sieve scripts compiled on every run
The role SHALL compile its Sieve scripts with `sievec -c /etc/dovecot/dovecot.conf` as an unconditional task (not a handler) after `dovecot.conf` is installed, reported as unchanged. Without `-c`, `sievec` ignores the configured plugins and fails with "unknown Sieve capability"; without a precompiled `.svbin`, Dovecot would compile at delivery time as the user, fail to write into `/etc/dovecot/sieve`, and silently skip the script.

#### Scenario: Plugin added after the script
- **GIVEN** the script files are unchanged but `dovecot.conf` newly loads `sieve_imapsieve`
- **WHEN** the role runs
- **THEN** every script is recompiled against the new configuration and a `.svbin` exists for each

### Requirement: Configuration matches the installed Dovecot
The role SHALL choose between the Dovecot 2.3 and 2.4 configuration templates by the output of `dovecot --version` (read even in check mode), not by the Ubuntu release, because 2.4 rejects a 2.3 file and 2.3 cannot read a 2.4 one, and during a release upgrade the release and the installed package disagree. Both templates SHALL describe the same setup.

#### Scenario: Release upgrade in progress
- **GIVEN** the host reports the new release but still has Dovecot 2.3 installed
- **WHEN** the role runs
- **THEN** it renders the 2.3 template

#### Scenario: Ubuntu 26.04
- **WHEN** `dovecot --version` reports 2.4
- **THEN** the 2.4 template is rendered

### Requirement: Configuration validated before install
The role SHALL validate a new `dovecot.conf` with `doveconf -n` before installing it and SHALL reload Dovecot on a change. A broken file SHALL never be installed, since a reload keeps the old configuration running and the fault would otherwise surface only at the next restart.

#### Scenario: Broken template
- **WHEN** the rendered configuration fails `doveconf -n`
- **THEN** the task fails and the previous `dovecot.conf` stays in place

### Requirement: ManageSieve for self-service filters
With `imap.managesieve.enabled`, Dovecot SHALL serve ManageSieve on `imap.managesieve.port` (4190) with a single listener (not the deprecated port 2000), storing each user's scripts in `~/sieve` with the active one at `~/.dovecot.sieve`, limited to `imap.managesieve.max_scripts` scripts of `imap.managesieve.max_script_size` each. With it disabled, nothing SHALL listen for ManageSieve, though the package stays installed.

#### Scenario: Nextcloud Mail edits a filter
- **WHEN** a client authenticates over STARTTLS on 4190
- **THEN** it can read and write that user's own scripts and no one else's

#### Scenario: Quota exceeded
- **WHEN** a user uploads an eleventh script with `max_scripts: 10`
- **THEN** the upload is refused

### Requirement: ManageSieve reachability left to the firewall
The ManageSieve listener SHALL bind every interface like the other listeners, and the role SHALL NOT decide who can reach it: off-host access is governed by the `firewall` role, which does not open 4190, while the host itself (including Nextcloud connecting to `mail.<domain>` over loopback) reaches it with a matching certificate. Failed ManageSieve logins SHALL appear in the same log the fail2ban `dovecot` jail reads.

#### Scenario: Off-host probe
- **WHEN** a host on the internet connects to port 4190
- **THEN** the connection is filtered, while port 993 accepts

#### Scenario: Local client
- **WHEN** the host connects to `mail.<domain>:4190` and issues STARTTLS
- **THEN** the certificate verifies for that name

### Requirement: Own log file
Dovecot SHALL log to the file `imap.conf.logfile` (default `/var/log/dovecot.log`) instead of syslog. That path is shared with the fail2ban `dovecot` jail, which names it independently, so the two SHALL be changed together.

#### Scenario: Failed login
- **WHEN** an IMAP or ManageSieve login fails
- **THEN** the failure is written to `imap.conf.logfile` with the client address

### Requirement: Log rotation owned by the role
Because diverting the log is this role's decision, the role SHALL install `/etc/logrotate.d/dovecot` (mode 0644) for `imap.conf.logfile`, rotating at `imap.logrotate.frequency` (weekly) and keeping `imap.logrotate.rotate` (26) generations, compressed with one cycle delayed, recreating the file `0600 root root`. It SHALL NOT use `copytruncate`; a `postrotate` `doveadm log reopen` SHALL run only when Dovecot is active and never fail the logrotate run.

#### Scenario: Rotation while Dovecot runs
- **WHEN** logrotate rotates the log
- **THEN** the old file is renamed, a fresh `0600 root:root` file is created, and Dovecot writes to the new inode without losing lines

#### Scenario: Rotation while Dovecot is down
- **WHEN** logrotate runs and Dovecot is stopped
- **THEN** the rotation succeeds without an error

#### Scenario: Testing the fragment by hand
- **WHEN** an operator runs `logrotate -d /etc/logrotate.d/dovecot` alone
- **THEN** it fails with "parent directory has insecure permissions", which is an artefact of skipping the global `su root adm`; the valid dry run is `logrotate -d /etc/logrotate.conf`

### Requirement: Loopback metrics endpoint
With `imap.metrics.enabled`, Dovecot SHALL export its own OpenMetrics on `imap.metrics.listen_address:imap.metrics.port` (127.0.0.1:9166 by default), with counters for authentication success and failure, mail deliveries, and IMAP commands by name. The role SHALL NOT expose the endpoint off-host.

#### Scenario: Scrape
- **WHEN** Prometheus on the host fetches `http://127.0.0.1:9166/metrics`
- **THEN** the auth, delivery and IMAP command metrics are returned

### Requirement: Maildir import tool
The role SHALL install `maildir-import` to `/usr/local/bin` (mode 0755, no secrets) for migrating an account from another server. It SHALL copy message files with `rsync` over SSH rather than over IMAP, so flags and folders are preserved and the TrainSpam rules never fire, and SHALL write into the Maildir named by `imap.conf.maildir` so an import cannot land where Dovecot does not look.

#### Scenario: Import an account
- **WHEN** the mail user runs `maildir-import user@old.example`
- **THEN** the source Maildir is copied into that user's Maildir with flags and folders intact and RSpamd learns nothing from it

### Requirement: Maildir import is additive and run as the user
`maildir-import` SHALL refuse to run as root, SHALL never delete on either end (no `--delete`), copying only what is new on a re-run, and SHALL divert the spam folders (`.Spam`, `.TrainSpam` unless `--spam-folder` is given) to a staging directory (`/srv/import` by default) for training instead of importing them, unless `--keep-spam`.

#### Scenario: Run as root
- **WHEN** root runs `maildir-import`
- **THEN** it exits with an error telling the operator to run as the mail user

#### Scenario: Second run
- **WHEN** the same import is run again
- **THEN** only new messages are copied and nothing is removed

### Requirement: Migration without agent forwarding
Because the `sshd` role disables agent forwarding, `maildir-import` SHALL take the SSH command to reach the source as an option (`-e`/`--rsh`), and its help SHALL direct the operator to a dedicated key authorised on the source with `restrict,from="<host>"` and removed afterwards, rather than relaxing `AllowAgentForwarding`.

#### Scenario: ssh -A
- **WHEN** an operator relies on a forwarded agent to reach the source
- **THEN** the access check fails with `Permission denied (publickey)` before anything is copied, with ssh's own error shown
