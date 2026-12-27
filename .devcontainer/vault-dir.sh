#!/usr/bin/env bash
# Prepares the host folder that devcontainer.json mounts at vault/:
# ~/.vault-ansible-drehtuer, a link to the vault/ of the main checkout.
# A git worktree has no vault/secret.txt of its own, since git ignores
# it, and devcontainer.json cannot name the main checkout. Runs on the
# host as part of the initializeCommand, before the container starts.
#
# In the main checkout the link leads back to its own vault/, so
# nothing changes there. The password itself is never read or copied.
set -euo pipefail

link="${HOME}/.vault-ansible-drehtuer"
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# The git folder all worktrees share lies in the main checkout.
git_dir="$(git -C "${repo}" rev-parse \
  --path-format=absolute --git-common-dir)"
vault="$(dirname "${git_dir}")/vault"

if [[ ! -d "${vault}" ]]; then
  echo "vault-dir: ${vault} is missing; using ${repo}/vault" >&2
  vault="${repo}/vault"
fi
if [[ ! -e "${vault}/secret.txt" ]]; then
  echo "vault-dir: no secret.txt in ${vault}; nothing vaulted can be" \
    "decrypted in the container" >&2
fi
if [[ -e "${link}" && ! -L "${link}" ]]; then
  echo "vault-dir: ${link} is not a link; remove it first" >&2
  exit 1
fi
ln -sfn "${vault}" "${link}"
