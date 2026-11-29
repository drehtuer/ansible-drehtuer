#!/usr/bin/env bash
# Drives this repo's automated checks the way an agent should: static
# tests always (fast, no container needed), molecule only if the
# Docker daemon is actually reachable (it needs one per role
# container). See ../../../doc/TESTING.adoc for what each layer
# catches.
#
# Runs inside the Dev Container. From the host, wrap it:
#   devcontainer exec --workspace-folder . .claude/skills/run-ansible/smoke.sh
# The host's docker socket is bind-mounted in, and `sudo host-access`
# at container start gives builder its group (see
# doc/environment-setup.adoc), so molecule needs no sudo.
#
# Usage: smoke.sh [--role=<role> ...]
# Extra args are passed straight through to `invoke test-molecule`.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$repo_root"

echo "== invoke test-static =="
invoke test-static

if docker info >/dev/null 2>&1; then
  echo "== invoke test-molecule $* =="
  invoke test-molecule "$@"
else
  cat <<'MSG'
== skipping invoke test-molecule: `docker info` failed ==
   Either the socket is not mounted, or this shell started before
   `sudo host-access` ran. See the Gotchas section in SKILL.md.
MSG
fi
