#!/usr/bin/env bash

set -euo pipefail
# set -x

# https://www.ssh-audit.com/hardening_guides.html#ubuntu_24_04_lts
#
# Generates the sshd host keys for a host and writes the
# vault-encrypted private keys into files/, where the role picks them
# up. Plaintext keys stay in keys/, which is gitignored.
#
#   ./generate_keys.sh <hostname>         a host that has none yet
#   ./generate_keys.sh --new <hostname>   replace the keys it has
#
# Without --new it refuses once encrypted keys exist: every client
# remembers the host by them. With --new it always makes new ones and
# never re-uses a plaintext copy left in keys/.

usage() {
  echo "Usage: ${0##*/} [--new] <hostname>" >&2
  exit 1
}

NEW=""
if [[ "${1:-}" == "--new" ]]; then
  NEW=1
  shift
fi
[[ "${#}" -eq 1 && -n "${1}" && "${1}" != -* ]] || usage

ROLE_DIR="$(readlink -f "$(dirname "${0}")/..")"
KEY_DIR="${ROLE_DIR}/keys"
FILE_DIR="${ROLE_DIR}/files"
HOSTNAME="${1}"

if [[ -z "${NEW}" ]]; then
  for file in "${FILE_DIR}/ssh_${HOSTNAME}_"*_key.aes256; do
    [[ -e "${file}" ]] || continue
    echo "${HOSTNAME} already has ${file##*/}; nothing was changed." >&2
    echo "To replace its host keys: ${0##*/} --new ${HOSTNAME}" >&2
    exit 1
  done
fi

umask 077
mkdir -p "${KEY_DIR}"

# Key types must match `sshd.host_keys` in the role defaults.
generate() {
  local type="${1}"
  shift
  local key="${KEY_DIR}/ssh_${HOSTNAME}_${type}_key"

  if [[ -n "${NEW}" ]]; then
    rm -f "${key}" "${key}.pub"
  fi
  if [[ ! -e "${key}" ]]; then
    ssh-keygen -q -t "${type}" "${@}" -N "" -C "sshd@${HOSTNAME}" -f "${key}"
    echo "${type}: generated" >&2
  else
    echo "${type}: using the plaintext key in keys/" >&2
  fi
  ansible-vault encrypt "${key}" \
    --output "${FILE_DIR}/$(basename "${key}").aes256" 1>/dev/null
  echo "  wrote ${FILE_DIR}/$(basename "${key}").aes256" >&2
}

generate ed25519
generate rsa -b 4096

exit 0
