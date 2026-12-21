#!/usr/bin/env bash
# Prepares the host folder that devcontainer.json mounts at ~/keepass:
# ~/.keepass-ansible, the same path on every machine, so the repository
# names no machine-specific one. Runs on the host as the
# initializeCommand, before the container starts.
#
# - KEEPASS_ANSIBLE_DIR set to a folder: ~/.keepass-ansible becomes a
#   link to it (Docker follows the link when it binds the folder).
# - KEEPASS_ANSIBLE_DIR unset: a link made earlier is kept, so setting
#   it once is enough, also for an editor started without it in its
#   environment. Without one, ~/.keepass-ansible is an empty folder: the
#   container starts, there is just no database for keepassxc-cli.
#
# A non-empty folder at ~/.keepass-ansible is never replaced.
set -euo pipefail

link="${HOME}/.keepass-ansible"
target="${KEEPASS_ANSIBLE_DIR:-}"

if [[ -n "${target}" && ! -d "${target}" ]]; then
  echo "keepass-dir: KEEPASS_ANSIBLE_DIR=${target} is not a folder; ignored" >&2
  target=""
fi

if [[ -n "${target}" ]]; then
  if [[ -d "${link}" && ! -L "${link}" ]]; then
    # An empty folder from an earlier start without KEEPASS_ANSIBLE_DIR.
    rmdir "${link}" 2>/dev/null || {
      echo "keepass-dir: ${link} is a folder with files in it; not replaced by a link to ${target}" >&2
      exit 0
    }
  fi
  ln -sfn "${target}" "${link}"
  exit 0
fi

# A link whose folder is gone (an unmounted drive) would stop the
# container from starting.
if [[ -L "${link}" && ! -e "${link}" ]]; then
  echo "keepass-dir: ${link} points to $(readlink "${link}"), which does not exist; replaced by an empty folder" >&2
  rm "${link}"
fi
mkdir -p "${link}"
