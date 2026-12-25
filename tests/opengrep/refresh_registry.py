"""
Rebuild tests/opengrep/registry/ from a checkout of opengrep-rules.

Usage: python3 tests/opengrep/refresh_registry.py <checkout>

The rules are written as one JSON file per directory of the checkout,
which opengrep reads like its YAML. See registry/README.adoc for where
they come from, their licence and why these.
"""

import json
import shutil
import sys
from pathlib import Path

import yaml

TARGET = Path(__file__).parent / "registry"
# The directories copied, each with the rules left out of it.
PACKS: dict[str, tuple[str, ...]] = {
    # ruff reports the same calls, as S310 and S603.
    "python/lang/security": (
        "dynamic-urllib-use-detected",
        "dangerous-subprocess-use-audit",
    ),
    "bash/lang/security": (),
    "bash/curl/security": (),
    "dockerfile/security": (),
    "yaml/docker-compose/security": (),
    "yaml/github-actions/security": (),
    # Reports every use of $host. The vhosts name their hosts, and the
    # catch-all default_server answers none of them.
    "generic/nginx/security": ("request-host-used",),
}


def rules_of(directory: Path, excluded: tuple[str, ...]) -> list[dict]:
    """Return the rules below a directory, sorted by id."""
    rules = []
    for path in sorted(directory.rglob("*.y*ml")):
        if ".test." in path.name or ".fixed." in path.name:
            continue
        content = yaml.safe_load(path.read_text())
        if isinstance(content, dict) and "rules" in content:
            rules += [rule for rule in content["rules"] if rule["id"] not in excluded]
    return sorted(rules, key=lambda rule: rule["id"])


def main() -> None:
    """Replace the rule files with those of the checkout."""
    checkout = Path(sys.argv[1])
    for old in TARGET.glob("*.json"):
        old.unlink()
    for pack, excluded in PACKS.items():
        rules = rules_of(checkout / pack, excluded)
        if not rules:
            raise SystemExit(f"no rules in {pack}")
        name = pack.removesuffix("/security").replace("/", "-")
        # Ids repeat between packs, and opengrep ignores the second one.
        for rule in rules:
            rule["id"] = f"{name}-{rule['id']}"
        text = json.dumps({"rules": rules}, indent=2, ensure_ascii=False)
        (TARGET / f"{name}.json").write_text(text + "\n")
        print(f"{name}: {len(rules)} rules")
    shutil.copy(checkout / "LICENSE", TARGET / "LICENSE")


if __name__ == "__main__":
    main()
