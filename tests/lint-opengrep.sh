#!/usr/bin/env bash
# Scan for security problems with opengrep and the rules in
# tests/opengrep/: a copy of registry rules, and this repository's own.
# Nothing is fetched. `invoke lint-security`, the commit hook and CI
# all run this script.
#
#   tests/lint-opengrep.sh [file...]             whole repository, or files
#   tests/lint-opengrep.sh --sarif-output=<file> also write SARIF
#
# Exit 1 on a finding.
set -euo pipefail
cd "$(dirname "$0")/.."

# One --config per registry file: given their folder, opengrep skips
# the JSON files in it without a word.
configs=(--config tests/opengrep/local)
for rules in tests/opengrep/registry/*.json; do
  configs+=(--config "${rules}")
done

options=() targets=()
for argument in "$@"; do
  case ${argument} in
    --*) options+=("${argument}") ;;
    *) targets+=("${argument}") ;;
  esac
done
((${#targets[@]})) || targets=(.)

# --force-exclude: .semgrepignore holds for files named here, too.
scan=(opengrep scan --quiet --error --force-exclude)
status=0
"${scan[@]}" "${configs[@]}" "${options[@]}" "${targets[@]}" || status=$?

# A bare `nosemgrep` would hide the very finding that reports it.
"${scan[@]}" --disable-nosem \
  --config tests/opengrep/local/suppressions.yaml "${targets[@]}" \
  || status=$?
exit "${status}"
