# Mirror repositories to GitHub

## Why

Forgejo becomes the primary forge, and GitHub keeps a public copy (`move-ci-to-forgejo`). GitHub Pages is served from that copy. The server allows push mirrors, but nothing sets one up.

## What Changes

- **ansible-forgejo creates the mirrors.** `group_vars/production/mirrors.yml` there names each mirrored repository, its address on GitHub and its branches. For this repository these are `main` and `gh-pages`.
- **No GitHub token.** Forgejo generates an SSH key pair per mirror. The public half becomes a deploy key with write access on the GitHub repository.
- **Only described mirrors.** The playbook fails on a mirror that is not described or differs, on one without a list of branches, and on one of a repository that holds secrets. ansible-forgejo itself therefore stays private.
- **`roles/forgejo` pins GitHub's host key** in `/var/lib/forgejo/.ssh/known_hosts`. Forgejo would otherwise accept whatever key the first connection shows.

## Capabilities

### New Capabilities

None

### Modified Capabilities

- `forgejo`: push mirrors authenticate with a key Forgejo holds, and the target's host key is pinned.

## Impact

- `roles/forgejo` and `doc/FORGEJO.adoc` here. The mirrors, their checks and the instructions are in ansible-forgejo ("Mirrors" in its `README.adoc`).
- Verified on `yuggoth`, then on `carcosa`. No maintenance window: the role adds one folder and one file, and restarts nothing.
- **The first push cannot be undone.** It replaces `main` on GitHub and deletes every branch and tag there that Forgejo does not mirror. It waits for the deploy key, so adding that key is the switch.
- **Order:** after GitHub's open pull requests are merged or closed and Forgejo's `main` contains all of GitHub's, and together with `move-ci-to-forgejo` 4.1 and 4.2, which lift the protection of `main` on GitHub and stop ansible-github from writing files. GitHub Pages follows after the first push. Sections 3 and 4 of `tasks.md` have the order across all the changes involved. `move-ci-to-forgejo` 6.5 and the public releases of `add-artifact-keeper` need the mirror.
