# Serve git over SSH from Forgejo

## Why

Forgejo was set up with git over HTTPS only, and SSH left as a later decision. With HTTPS every client needs a personal access token stored somewhere; an SSH key can stay in an agent or on a hardware token.

## What Changes

- `sshd` accepts the user `git` with the keys Forgejo knows, through `AuthorizedKeysCommand`, on the WireGuard tunnel addresses only.
- Forgejo offers SSH clone URLs (`DISABLE_SSH = false`). Its built-in SSH server stays off, and it writes no `authorized_keys` file.
- The system user `git` gets `/bin/sh` instead of `nologin`, because `sshd` runs the forced command through the login shell.

## Capabilities

### New Capabilities

None

### Modified Capabilities

- `forgejo`: git over SSH as well as HTTPS.
- `sshd`: a block for the user `git`.

## Impact

- `roles/sshd`, `roles/forgejo`, `doc/FORGEJO.adoc`, `lab.sh verify`. No new port and no firewall change.
- Both playbooks, `sshd` and `forgejo`, have to run, in either order: with one of them missing, SSH logins as `git` are refused and nothing else changes.
- Verified on `yuggoth`, then on `carcosa`. No maintenance window: `sshd` keeps open sessions over its restart, and Forgejo restarts in seconds. Keep a session open while `sshd` is deployed.
