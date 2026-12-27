#!/usr/bin/env bash
# Prepares what a git worktree lacks inside the Dev Container: the
# vault password and the git folder, which both lie in the main
# checkout. devcontainer.json cannot name that one, so this script puts
# three entries into a folder it can name, ~/.devcontainer-ansible/
# followed by the checkout's whole path, so that no two checkouts share
# one, and devcontainer.json mounts them:
#
# - vault       link to vault/ of the main checkout, for secret.txt,
#               which git ignores and a worktree therefore never has.
# - git-common  link to the main checkout's .git, which all worktrees
#               share.
# - git         mounted over .git. In a worktree .git is a file with
#               the host's path to git-common; this copy names the path
#               in the container. The one on the host stays as it is.
#
# In the main checkout all three lead back to its own folders, so
# nothing changes there. The password is never read or copied. Runs on
# the host as part of the initializeCommand, before the container
# starts.
set -euo pipefail

# The mount target of git-common in devcontainer.json.
git_target=/home/builder/git-common

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dir="${HOME}/.devcontainer-ansible${repo}"

git_common="$(git -C "${repo}" rev-parse \
  --path-format=absolute --git-common-dir)"
git_dir="$(git -C "${repo}" rev-parse --absolute-git-dir)"
vault="$(dirname "${git_common}")/vault"

if [[ ! -d "${vault}" ]]; then
  echo "worktree-dirs: ${vault} is missing; using ${repo}/vault" >&2
  vault="${repo}/vault"
fi
if [[ ! -e "${vault}/secret.txt" ]]; then
  echo "worktree-dirs: no secret.txt in ${vault}; nothing vaulted can" \
    "be decrypted in the container" >&2
fi

mkdir -p "${dir}"
ln -sfn "${vault}" "${dir}/vault"
ln -sfn "${git_common}" "${dir}/git-common"
if [[ -d "${repo}/.git" ]]; then
  ln -sfn "${git_common}" "${dir}/git"
else
  # Written in place: a running container has this very file mounted.
  if [[ -L "${dir}/git" ]]; then
    rm "${dir}/git"
  fi
  echo "gitdir: ${git_target}/${git_dir#"${git_common}/"}" >"${dir}/git"
fi
