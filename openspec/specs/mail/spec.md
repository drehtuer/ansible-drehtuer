# mail Specification

## Purpose

Postfix as the public MX and submission server for every served domain: which addresses it accepts, who may send as whom, how mail is protected in transit, how it hands mail to RSpamd and Dovecot, and the MTA-STS policy it publishes.

## Requirements

### Requirement: Every served domain is a mailbox domain
The role SHALL render `virtual_mailbox_domains` as `[domain] + domain_aliases`, so every served domain accepts mail as a first-class mail domain, and SHALL set `virtual_alias_domains` explicitly empty, so that the alias map is purely a rewriting table and `virtual_mailbox_domains` is the single answer to which domains this host accepts mail for.

#### Scenario: Ordinary account at the secondary domain
- **WHEN** a message arrives for `<account>@drehtuer.de`
- **THEN** Postfix treats it as a virtual mailbox address and delivers it over LMTP to Dovecot
- **AND** it is never routed off-host or refused as an unauthorised relay

#### Scenario: Alias map does not define domains
- **WHEN** `postconf virtual_alias_domains` is queried on the host
- **THEN** the value is empty

### Requirement: One inbox per account across all domains
Mail for virtual mailbox domains SHALL be delivered by LMTP to Dovecot (`virtual_transport = lmtp:unix:private/dovecot-lmtp`), which strips the domain before the user lookup, so `<account>@<any served domain>` lands in the same Maildir of the same system account.

#### Scenario: Same account at two domains
- **WHEN** messages are sent to `<account>@drehtuer.net` and `<account>@drehtuer.de`
- **THEN** both arrive in the one Maildir of that account

### Requirement: The host name is delivered by the local transport
`$myhostname` (`mail.<domain>`) SHALL be listed in `mydestination` together with `localhost.$mydomain` and `localhost`, and SHALL NOT be listed in `virtual_mailbox_domains`, because Postfix does not define which class wins for a name in both. Mail to the host name is validated against `local_recipient_maps` (passwd plus `/etc/aliases`), not against `/etc/vmailbox`. Re-establish this on the host before editing either list.

#### Scenario: Mail to root at the host name
- **WHEN** a message is sent to `root@mail.<domain>`
- **THEN** Postfix delivers it with `relay=local`, applies the `root` alias from `mail.aliases`, and passes the rewritten `<account>@<domain>` to Dovecot over LMTP
- **AND** the log carries no "do not list domain in BOTH" warning

### Requirement: Every alias exists on every served domain
The role SHALL generate each `mail.aliases` entry in `/etc/valiases` for the primary domain and for every entry in `domain_aliases`, with the right-hand side always on the primary domain, and the same entries in `/etc/aliases` for local delivery. There SHALL NOT be an `@domain` catch-all.

#### Scenario: postmaster at the secondary domain
- **WHEN** a message is sent to `postmaster@drehtuer.de`
- **THEN** it is forwarded exactly where `postmaster@drehtuer.net` is forwarded

#### Scenario: Unknown address is not swallowed by a catch-all
- **WHEN** a message is sent to an address that is neither an account nor an alias
- **THEN** no catch-all mailbox receives it

### Requirement: Recipients are validated during the SMTP transaction
The role SHALL render `/etc/vmailbox` as every account in `users.users` and every alias in `mail.aliases`, each crossed with every served domain, use it as `virtual_mailbox_maps`, and set `smtpd_reject_unlisted_recipient = yes`, so an unknown recipient is refused at RCPT time and this host never generates backscatter for it. `$myhostname` and `localhost` SHALL NOT be in that map.

#### Scenario: Unknown recipient
- **WHEN** a client issues `RCPT TO:<no-such-user@drehtuer.net>` (or the same at `drehtuer.de`)
- **THEN** Postfix answers `550 5.1.1 ... User unknown in virtual mailbox table`
- **AND** no bounce is generated afterwards

#### Scenario: Alias without a mailbox is accepted
- **WHEN** a client issues `RCPT TO:<postmaster@drehtuer.de>`
- **THEN** the recipient is accepted, because `virtual_alias_maps` is consulted before the mailbox map

#### Scenario: Trusted networks do not bypass the check
- **GIVEN** a client connecting from loopback (within `mynetworks`)
- **WHEN** it names an unknown recipient at a served domain
- **THEN** the recipient is still refused

### Requirement: postmaster can never be dropped from the recipient map
Before rendering `/etc/vmailbox` the role SHALL assert that `users.users` is non-empty and that `postmaster` is either an alias in `mail.aliases` or an account, and SHALL fail the run otherwise, because an address missing from the map is refused at the door and `postmaster@` receives the DMARC aggregate reports.

#### Scenario: Inventory without postmaster
- **GIVEN** `mail.aliases` has no `postmaster` entry and no account is named `postmaster`
- **WHEN** the mail role runs
- **THEN** the run fails before `/etc/vmailbox` is written

### Requirement: Maps are compiled before Postfix starts or reloads
The handlers that compile `/etc/aliases`, `/etc/valiases`, `/etc/vmailbox` and `/etc/sender_logins` SHALL be defined before the Postfix restart and reload handlers (Ansible runs handlers in definition order), and the role SHALL flush handlers after rendering the maps, so Postfix never runs against a `main.cf` that names a missing `.db` (which answers `451 4.3.0` to every recipient).

#### Scenario: From-scratch provision
- **GIVEN** a host where none of the `.db` files exist
- **WHEN** the mail role runs
- **THEN** every map is compiled before Postfix is restarted or reloaded
- **AND** no recipient is deferred with `451 4.3.0` during the run

### Requirement: Address maps are not world-readable
The map sources and their compiled `.db` files (`/etc/aliases`, `/etc/valiases`, `/etc/vmailbox`, `/etc/sender_logins`) SHALL be `0640 root:postfix`. The mode of the compiled files SHALL be enforced by a task on every run, not by a handler, because `newaliases` and `postmap` create them `0644 root:root`.

#### Scenario: A hand-run postmap resets the mode
- **GIVEN** an operator ran `postmap /etc/vmailbox` by hand, leaving the `.db` `0644 root:root`
- **WHEN** the mail role runs, even with no map content changed
- **THEN** the `.db` file is `0640 root:postfix` again

### Requirement: The host is not an open relay
Relaying SHALL be permitted only to `mynetworks` (`127.0.0.0/8` and `[::1]/128`) and SASL-authenticated clients; everything else to a non-local destination SHALL be refused with `reject_unauth_destination`, and `relay_domains` SHALL be empty.

#### Scenario: Unauthenticated relay attempt
- **WHEN** an off-host client without authentication sends from any sender, including a local one, to a third-party recipient
- **THEN** Postfix refuses it with `554 5.7.1 Relay access denied`

#### Scenario: Inbound mail for a served domain
- **WHEN** an off-host client sends to a valid address at a served domain
- **THEN** the message is accepted, as an MX must

### Requirement: Submission requires TLS and authentication
Port 587 (`submission` in `master.cf`) SHALL require TLS (`smtpd_tls_security_level=encrypt`) and offer SASL authentication only after STARTTLS, with SASL delegated to Dovecot (`smtpd_sasl_type = dovecot`, `smtpd_sasl_path = private/auth`). Port 25 SHALL NOT offer `AUTH` at all.

#### Scenario: AUTH before STARTTLS on 587
- **WHEN** a client issues `AUTH` on port 587 before STARTTLS
- **THEN** Postfix answers `530 Must issue a STARTTLS command first`

#### Scenario: Port 25
- **WHEN** a client reads the EHLO response on port 25, before or after STARTTLS
- **THEN** no `AUTH` capability is offered

### Requirement: An authenticated login may only use envelope senders it owns
On the submission port `reject_authenticated_sender_login_mismatch` SHALL come first in the sender restrictions (`mua_sender_restrictions`), checked against `/etc/sender_logins`: each account owns its own address on every served domain, and each alias belongs to every account its forwards lead to, following alias chains. Other listeners SHALL NOT carry the check, since they offer no SASL.

#### Scenario: Owned addresses
- **WHEN** an authenticated account sends with its own address on either domain, an alias reached through a chain such as `postmaster -> root -> <account>`, or a null sender
- **THEN** the sender is accepted

#### Scenario: Addresses not owned
- **WHEN** an authenticated account sends as another account's address, an alias owned by another account, an unlisted address or a foreign domain
- **THEN** Postfix refuses it with `553 5.7.1 ... not owned by user`

#### Scenario: Unauthenticated local senders
- **WHEN** a local service on 127.0.0.1 submits without a login
- **THEN** the ownership check does not apply

#### Scenario: Alias leading to no account
- **GIVEN** an alias whose forwards reach no account in `users.users`
- **WHEN** `/etc/sender_logins` is rendered
- **THEN** the alias has no line, so nobody can send as it

### Requirement: VRFY is disabled
Postfix SHALL set `disable_vrfy_command = yes`, so the SMTP dialogue does not disclose which addresses exist.

#### Scenario: VRFY probe
- **WHEN** a client issues `VRFY root` or `VRFY <invented name>`
- **THEN** both are answered `502 5.5.1 VRFY command is disabled`

### Requirement: Inbound TLS
The SMTP server SHALL offer STARTTLS on every listener with the Let's Encrypt certificate from `mail.ssl`, TLS 1.2 or newer only, `high` ciphers, a TLS line in the `Received:` header, and `smtpd_tls_loglevel = 1`. On port 25 TLS SHALL stay optional (`may`) so senders without TLS can still deliver.

#### Scenario: Legacy protocol
- **WHEN** a client attempts TLS 1.0 or 1.1
- **THEN** the handshake is refused

### Requirement: Outbound TLS is opportunistic
Outbound delivery SHALL set `smtp_tls_security_level = may`: try STARTTLS with every peer and fall back to cleartext only for peers that do not offer it, with TLS 1.2 or newer, `high` ciphers and `smtp_tls_loglevel = 1` so every delivery logs whether and how it was encrypted. Mandatory TLS (`encrypt`) SHALL NOT be used, since it would bounce mail to servers without TLS.

#### Scenario: Peer offers STARTTLS
- **WHEN** the host delivers to a server that offers STARTTLS
- **THEN** the session is encrypted and `/var/log/mail.log` records `TLS connection established to`

#### Scenario: Peer without STARTTLS
- **WHEN** the host delivers to a server that does not offer STARTTLS
- **THEN** the message is delivered in cleartext rather than bounced

### Requirement: RSpamd filters all mail and fails open
Postfix SHALL pass both SMTP and locally submitted mail to RSpamd as a milter on `inet:127.0.0.1:<spam.milter_port>` (`smtpd_milters` and `non_smtpd_milters`, protocol 6) with `milter_default_action = accept`, so an unreachable RSpamd degrades mail to unfiltered and unsigned rather than undelivered.

#### Scenario: RSpamd unreachable
- **GIVEN** RSpamd is stopped
- **WHEN** a message arrives
- **THEN** Postfix accepts and delivers it without spam headers or DKIM signature

#### Scenario: RSpamd running
- **WHEN** a message is delivered
- **THEN** it carries RSpamd's verdict headers

### Requirement: Postfix's own bounces are signed
Postfix SHALL set `internal_mail_filter_classes = bounce`, so DSNs pass through the milter and leave DKIM-signed as `MAILER-DAEMON@<primary domain>`, which aligns under `adkim=s`. `notify` SHALL NOT be included. This SHALL NOT be enabled without recipient validation, since signing bounces makes backscatter deliverable.

#### Scenario: Genuine delivery failure
- **WHEN** Postfix generates a DSN for a message it cannot deliver
- **THEN** RSpamd logs the DSN and it leaves with a DKIM signature for the primary domain

### Requirement: One host identity on the primary domain
Postfix SHALL use `myhostname = mail.<domain>` (the name in the certificate), `myorigin = $mydomain` and `smtpd_banner = $mydomain ESMTP`, all on the primary domain, whichever served domain a message belongs to.

#### Scenario: HELO name
- **WHEN** the host connects to another server
- **THEN** it introduces itself as `mail.drehtuer.net`

### Requirement: Postfix serves IPv4 and IPv6
Postfix SHALL listen on all interfaces for both address families (`inet_interfaces = all`, `inet_protocols = all`), and `mynetworks` SHALL cover loopback for both.

#### Scenario: IPv6 delivery
- **WHEN** a sender connects to port 25 over IPv6
- **THEN** the connection is accepted the same as over IPv4

### Requirement: MTA-STS policy per served domain
The role SHALL serve one MTA-STS policy (RFC 8461) per domain in `http.domains` at `https://mta-sts.<domain>/.well-known/mta-sts.txt`, over IPv4 and IPv6, as `text/plain` with status 200 and no redirect, naming `mail.<domain>` as the MX and taking `mode` and `max_age` from `mail.mta_sts`. Every other path on that name SHALL answer 404.

#### Scenario: Policy fetch
- **WHEN** a sender fetches `https://mta-sts.drehtuer.de/.well-known/mta-sts.txt`
- **THEN** it receives `200 text/plain` with `version: STSv1`, the configured mode and max_age, and `mx: mail.drehtuer.de`

#### Scenario: Other path
- **WHEN** any other path on `mta-sts.<domain>` is requested
- **THEN** the answer is 404

### Requirement: MTA-STS policy changes are announced and reversible
The `id` of the `_mta-sts` TXT records SHALL be derived from `mail.mta_sts` (`mail_mta_sts_id`), so any policy change changes the id and senders re-fetch. An enforced policy SHALL be backed out by switching to `testing`, never `none`, because removing the policy does not reach senders that cached it until `max_age` runs out.

#### Scenario: Mode change
- **WHEN** `mail.mta_sts.mode` changes
- **THEN** `mail_mta_sts_id` changes with it

#### Scenario: Senders fail to deliver under the policy
- **GIVEN** production enforces the policy
- **WHEN** senders are found failing to deliver because of it
- **THEN** the mode is set back to `testing`, not `none`
