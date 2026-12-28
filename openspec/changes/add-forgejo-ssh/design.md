# Design

## The system sshd, not Forgejo's own server

Forgejo's built-in server would need its own port, its own host key and its own algorithm list, kept at the post-quantum key exchange separately. The system `sshd` already has all of that. The cost is a block for one user in `roles/sshd`.

## Tunnel only

Forgejo is reachable through the tunnel only, but `sshd` listens on every address. Without a restriction, SSH would be the one way to reach the forge from the internet. The `Match` on `LocalAddress` gives `git` a key source on the tunnel addresses alone. The first value wins in `sshd_config`, so the tunnel block comes first and the general `git` block after it.

## Keys come from the running Forgejo

`forgejo keys` asks the server on loopback for the offered key and prints it with a forced command and `restrict`. An `authorized_keys` file would be a second copy that Forgejo has to rewrite, so `SSH_CREATE_AUTHORIZED_KEYS_FILE` is off and `sshd` ignores such a file (`AuthorizedKeysFile none`).

`sshd` requires the command and every directory above it to be root-owned and not writable by others. `/usr/local/bin/forgejo` is.

## Where the setting lives

`roles/sshd` writes the block wherever `forgejo` is defined, and reads the user, the paths and the tunnel addresses from the variables `roles/forgejo` uses, so they cannot drift apart. A drop-in from `roles/forgejo` is not possible: `sshd_config` includes none, on purpose.
