# Settle which roles refresh the apt cache

## Why

Refreshing the apt cache is inconsistent between roles, by history rather than decision. `apt` refreshes it (with `cache_valid_time: 3600`), `database`, `mail` and `spam` pass `update_cache: true` on their install tasks (without `cache_valid_time`, so on every run), and `upgrade` refreshes for its own reasons. The other package-installing roles assume the cache is already fresh, so running for example `playbooks/cron.yml` on a host where `playbooks/apt.yml` has never run fails with "No package matching 'cron' is available". A reader cannot tell from a role whether it is meant to be self-sufficient. The molecule scenarios hit this because they converge one role on its own, and work around it with a `prepare.yml` that refreshes the cache. It has never affected `carcosa`, because `apt.yml` always runs first and `playbooks/site.yml` runs `apt` second, behind `system` only.

## What Changes

Decide one rule and apply it to every role. The options:

1. **Only `apt` refreshes.** Remove `update_cache` from `database`, `mail` and `spam`; every role relies on `apt` having run, which `site.yml` guarantees and each standalone playbook already states in its header comment ("On a fresh host, run playbooks/apt.yml first"). Fast, one place; standalone playbooks still fail on a fresh host.
2. **Every role refreshes, with `cache_valid_time`.** Each install task passes `update_cache: true` and `cache_valid_time: 3600`, so only the first role in a run actually downloads lists. Every role self-sufficient, molecule `prepare.yml` files become unnecessary; slower only when the cache is stale, and the setting is duplicated across ~20 roles.
3. **Status quo, documented.** Keep the split but state in each role why it does or does not refresh.

Constraint for every option: `dns` must not refresh the cache. A refresh resolves the mirrors through the resolver that role repairs; that made a `resolved.conf` fix undeployable while the local stub answered SERVFAIL, until the refresh was dropped from `dns` (see the comment on its install task).

`upgrade` keeps its own unconditional refresh either way: it must see the newest packages of the current release before switching.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None yet. Once decided, option 1 or 2 adds a requirement to the `apt` spec (and to the specs of the roles that change); the deltas are written then.

## Impact

- Install tasks of `database`, `mail`, `spam` (option 1) or of every package-installing role except `dns` (option 2) — roles of several capabilities.
- The header comment "On a fresh host, run playbooks/apt.yml first - the apt role is the only one that refreshes the apt cache" in the standalone playbooks (`system`, `users`, `sshd`, `time`, `cron`, `http`, `backup`, `imap`, `analytics`, `dns`, `fail2ban`, `fail2ban_ui`, `monitoring`, `docker`, `database`, `cloud`, `valheim`, `firewall`), which is inaccurate today since `database`, `mail` and `spam` also refresh.
- `roles/*/molecule/default/prepare.yml` cache refreshes (removable under option 2).
