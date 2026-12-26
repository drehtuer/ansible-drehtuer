#!/usr/bin/env bash
# Gate a pull request on the security findings it adds: run ruff
# and opengrep over the repository, and let reviewdog keep the findings
# on added lines. Those fail this script, and in CI become review
# comments.
#
#   tests/review-security.sh [base]   compare with base, print findings
#
# In CI, REVIEWDOG_REPORTER names the reporter that posts the comments
# (github-pr-review, on Forgejo gitea-pr-review), which then takes the
# changed lines from the pull request instead of from base.
set -euo pipefail
cd "$(dirname "$0")/.."

base=${1:-origin/main}
reporter=${REVIEWDOG_REPORTER:-local}
work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT

# Both exit 1 on a finding, which reviewdog judges below. A
# tool that failed to run leaves no valid report, and stops the script.
ruff check --output-format sarif --output-file "${work}/ruff.sarif" . \
  || true
opengrep_log="${work}/opengrep.log"
tests/lint-opengrep.sh --sarif-output="${work}/opengrep.sarif" \
  > "${opengrep_log}" 2>&1 || true

filter=(-filter-mode=added -fail-level=any -reporter="${reporter}")
[[ ${reporter} == local ]] \
  && filter+=(-diff="git diff --merge-base ${base}")

status=0
for tool in ruff opengrep; do
  report="${work}/${tool}.sarif"
  if ! python3 -c 'import json, sys
sys.exit(not json.load(open(sys.argv[1]))["runs"])' "${report}"; then
    echo "error: ${tool} wrote no report" >&2
    [[ ${tool} == opengrep ]] && cat "${opengrep_log}" >&2
    exit 1
  fi
  echo "== ${tool}"
  reviewdog -f=sarif -name="${tool}" "${filter[@]}" < "${report}" \
    || status=1
done
exit "${status}"
