"""
Fail on known vulnerabilities a branch adds to the lock files.

Usage: python3 tests/check_deps.py [base]

Scans uv.lock and package-lock.json with OSV-Scanner twice: as they are
now, and as they were where the branch left base (origin/main). Only
what is new counts, so an advisory published for a version that is
already on main blocks nobody; Renovate's vulnerability alerts report
those. Needs network access for the advisories. Run by
`invoke check-deps` and by .github/workflows/lint.yml.
"""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

LOCK_FILES = ("uv.lock", "package-lock.json")
# A package, its version, and the ids of one vulnerability.
Finding = tuple[str, str, str]


def git(*args: str) -> bytes:
    """Return the output of a git command."""
    return subprocess.run(  # noqa: S603 - no shell, fixed arguments
        ["git", *args],  # noqa: S607 - git from PATH, like every tool here
        capture_output=True,  # gate test: next to a suppressed finding
        check=True,
    ).stdout


def scan(directory: Path) -> set[Finding]:
    """Return the vulnerabilities of the lock files in a directory."""
    command = ["osv-scanner", "scan", "source", "--format", "json"]
    for name in LOCK_FILES:
        command += ["--lockfile", str(directory / name)]
    result = subprocess.run(command, capture_output=True)  # noqa: S603 - no shell
    # 1 means vulnerabilities were found; anything above is a failure.
    if result.returncode > 1:
        raise SystemExit(f"osv-scanner failed:\n{result.stderr.decode()}")
    return findings(json.loads(result.stdout))


def findings(report: dict) -> set[Finding]:
    """Read the vulnerabilities out of an OSV-Scanner report."""
    return {
        (
            package["package"]["name"],
            package["package"]["version"],
            # Every name of one vulnerability, so it is reported once.
            ", ".join(sorted(set(group["ids"]) | set(group.get("aliases") or []))),
        )
        for result in report.get("results") or []
        for package in result["packages"]
        for group in package.get("groups") or []
    }


def added(before: set[Finding], after: set[Finding]) -> list[Finding]:
    """
    Return the findings that are new.

    By package and vulnerability, not by version: an update that stays
    vulnerable to the same thing introduces nothing.
    """
    known = {(name, ids) for name, _, ids in before}
    return sorted(finding for finding in after if (finding[0], finding[2]) not in known)


def main() -> None:
    """Compare the two scans and exit 1 on anything new."""
    base = sys.argv[1] if len(sys.argv) > 1 else "origin/main"
    fork = git("merge-base", base, "HEAD").decode().strip()
    with tempfile.TemporaryDirectory() as directory:
        for name in LOCK_FILES:
            (Path(directory) / name).write_bytes(git("show", f"{fork}:{name}"))
        before = scan(Path(directory))
    after = scan(Path())
    new = added(before, after)
    for name, version, ids in new:
        print(f"{name} {version}: {ids}")
    print(f"{len(new)} new vulnerabilities, {len(after) - len(new)} already on {base}.")
    if new:
        sys.exit(1)


if __name__ == "__main__":
    main()
