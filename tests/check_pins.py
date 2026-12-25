# /// script
# requires-python = ">=3.12"
# dependencies = ["pyyaml==6.0.5"]
# ///
"""
Check that every pinned release tarball's checksum matches upstream.

Renovate moves a pin's `version` but cannot compute the checksum
beside it, and twice a version reached `main` with the previous
release's checksum still in place (Nextcloud 35.0.3 in #186,
Prometheus 3.16.0 in #193). The deploy then fails at the download -
safely, before the host is touched, but only once someone runs it.
This catches it on the pull request instead.

A pin is a `# renovate: ... depName=<name>` comment directly above a
`version:` key. If the mapping holding that `version` also holds a
`checksum` or `checksums`, the values are compared against the
checksum file upstream publishes for that version. A pin with a
checksum and no entry in `UPSTREAM` is an error, not a skip, so a new
one cannot go unchecked by being forgotten here.

Needs network access, which is why it is not part of `invoke
test-static`. Run it as `invoke check-pins`, or directly:

  python3 tests/check_pins.py

`--write` fills the published values in instead of reporting them.
Renovate runs that after moving a pin, as

  uv run --script tests/check_pins.py --write

which takes PyYAML from the block at the top of this file, since
Renovate's image has uv but not this repository's toolchain.
"""

import argparse
import re
import sys
import urllib.request
from collections.abc import Callable
from functools import cache
from pathlib import Path

import yaml

ROOTS = ("roles", "inventories")
RENOVATE = re.compile(r"#\s*renovate:.*\bdepName=(?P<dep>\S+)")
SHA256 = re.compile(r"^[0-9a-f]{64}$")


def fetch(url: str) -> str:
    """Return the body of a URL as text."""
    if not url.startswith("https://"):
        raise ValueError(f"not an https URL: {url}")
    request = urllib.request.Request(  # noqa: S310 - https only
        url, headers={"User-Agent": "check-pins"}
    )
    with urllib.request.urlopen(  # noqa: S310 - https only
        request, timeout=60
    ) as response:
        return response.read().decode()


def nextcloud(version: str) -> tuple[str, dict[str, str]]:
    """Return the `checksum` of the .tar.bz2 the role downloads."""
    url = f"https://download.nextcloud.com/server/releases/nextcloud-{version}.tar.bz2.sha256"
    return url, {"checksum": fetch(url).split()[0]}


def prometheus(version: str) -> tuple[str, dict[str, str]]:
    """Return one `checksums` entry per architecture, linux builds only."""
    url = f"https://github.com/prometheus/prometheus/releases/download/v{version}/sha256sums.txt"
    build = re.compile(
        rf"^(?P<sum>[0-9a-f]{{64}})\s+prometheus-{re.escape(version)}"
        r"\.linux-(?P<arch>\w+)\.tar\.gz$"
    )
    sums = {m["arch"]: m["sum"] for m in map(build.match, fetch(url).splitlines()) if m}
    return url, {f"checksums.{arch}": value for arch, value in sums.items()}


def forgejo(version: str) -> tuple[str, dict[str, str]]:
    """
    Return one `checksums` entry per architecture, from Codeberg.

    Codeberg publishes one `.sha256` file per binary rather than one
    list, so each architecture the repo pins is fetched on its own.
    """
    base = (
        "https://codeberg.org/forgejo/forgejo/releases/download/"
        f"v{version}/forgejo-{version}-linux-"
    )
    sums = {arch: fetch(f"{base}{arch}.sha256").split()[0] for arch in ("amd64", "arm64")}
    return f"{base}<arch>.sha256", {f"checksums.{a}": v for a, v in sums.items()}


def artifact_keeper(version: str) -> tuple[str, dict[str, str]]:
    """Return one `checksums` entry per architecture, from GitHub."""
    base = (
        "https://github.com/artifact-keeper/artifact-keeper/releases/download/"
        f"v{version}/artifact-keeper-linux-"
    )
    sums = {arch: fetch(f"{base}{arch}.tar.gz.sha256").split()[0] for arch in ("amd64", "arm64")}
    return f"{base}<arch>.tar.gz.sha256", {f"checksums.{a}": v for a, v in sums.items()}


def forgejo_runner(version: str) -> tuple[str, dict[str, str]]:
    """Return one `checksums` entry per architecture, a `.sha256` file each."""
    base = (
        "https://code.forgejo.org/forgejo/runner/releases/download/"
        f"v{version}/forgejo-runner-{version}-linux-"
    )
    sums = {arch: fetch(f"{base}{arch}.sha256").split()[0] for arch in ("amd64", "arm64")}
    return f"{base}<arch>.sha256", {f"checksums.{a}": v for a, v in sums.items()}


# depName -> how to get the published checksums for a version, keyed
# by the path of the field they belong in.
UPSTREAM: dict[str, Callable[[str], tuple[str, dict[str, str]]]] = {
    "artifact-keeper/artifact-keeper": artifact_keeper,
    "forgejo/forgejo": forgejo,
    "forgejo/runner": forgejo_runner,
    "nextcloud/server": nextcloud,
    "prometheus/prometheus": prometheus,
}


@cache
def published(dep: str, version: str) -> tuple[str, dict[str, str]]:
    """Fetch the checksums for a version once, however often it is pinned."""
    return UPSTREAM[dep](version)


def mappings(node: yaml.Node):
    """Every mapping node in a composed document, depth first."""
    if isinstance(node, yaml.MappingNode):
        yield node
        for _, value in node.value:
            yield from mappings(value)
    elif isinstance(node, yaml.SequenceNode):
        for item in node.value:
            yield from mappings(item)


def pinned(mapping: yaml.MappingNode) -> dict[str, yaml.ScalarNode]:
    """Return the checksum fields of a pin's mapping, flattened to paths."""
    found = {}
    for key, value in mapping.value:
        if key.value == "checksum" and isinstance(value, yaml.ScalarNode):
            found["checksum"] = value
        elif key.value == "checksums" and isinstance(value, yaml.MappingNode):
            for arch, digest in value.value:
                found[f"checksums.{arch.value}"] = digest
    return found


def pins(path: Path):
    """(line, dep, version, checksums) for every Renovate pin in a file."""
    text = path.read_text()
    comments = {
        number: match["dep"]
        for number, line in enumerate(text.splitlines())
        if (match := RENOVATE.search(line))
    }
    if not comments:
        return
    # compose() rather than load(): it keeps line numbers, and leaves
    # `!vault` and other tags alone instead of failing on them.
    for document in yaml.compose_all(text, Loader=yaml.SafeLoader):
        for mapping in mappings(document):
            for key, value in mapping.value:
                line = key.start_mark.line
                if key.value == "version" and line - 1 in comments:
                    yield line + 1, comments[line - 1], value.value, pinned(mapping)


def check(path: Path, line: int, dep: str, version: str, nodes: dict) -> list:
    """Return what is wrong with one pin, or nothing."""
    found = {field: str(node.value).strip() for field, node in nodes.items()}
    where = f"{path}:{line} {dep} {version}"
    if dep not in UPSTREAM:
        return [
            f"{where}: has a checksum, but tests/check_pins.py cannot verify"
            " it - add it to UPSTREAM"
        ]
    url, expected = published(dep, version)
    errors = [
        f"{where}: {field} is not a SHA-256"
        for field, value in found.items()
        if not SHA256.match(value)
    ]
    for field, value in sorted(expected.items()):
        if field not in found:
            continue  # an architecture the repo does not deploy
        if found[field] != value:
            errors.append(f"{where}: {field} is {found[field]}, upstream says {value} ({url})")
    for field in sorted(set(found) - set(expected)):
        errors.append(f"{where}: {field} has no upstream checksum ({url})")
    return errors


def write(path: Path) -> None:
    """
    Replace a file's outdated checksums with the published ones.

    Only the characters of each value change, so formatting, quoting and
    comments stay as they are. A pin without an `UPSTREAM` entry is left
    alone, for `check` to report.
    """
    text = path.read_text()
    edits = []
    for _, dep, version, nodes in pins(path):
        if not nodes or dep not in UPSTREAM:
            continue
        _, expected = published(dep, version)
        for field, node in nodes.items():
            start, end = node.start_mark.index, node.end_mark.index
            old = str(node.value).strip()
            new = expected.get(field, old)
            # An empty value has no characters to replace.
            if old and new != old:
                edits.append((start, end, text[start:end].replace(old, new)))
    # Back to front, so earlier positions stay valid.
    for start, end, value in sorted(edits, reverse=True):
        text = text[:start] + value + text[end:]
    if edits:
        path.write_text(text)
        print(f"wrote {len(edits)} checksums to {path}")


def main(argv: list[str] | None = None) -> int:
    """Check every pin and report; non-zero exit on any problem."""
    parser = argparse.ArgumentParser(description="Check pinned checksums against upstream.")
    parser.add_argument(
        "--write", action="store_true", help="fill in the published checksums, then check"
    )
    args = parser.parse_args(argv)
    checked, errors = 0, []
    for root in ROOTS:
        for path in sorted(Path(root).rglob("*.yml")):
            if args.write:
                write(path)
            for line, dep, version, found in pins(path):
                if not found:
                    continue  # an image or a tool: Renovate pins those whole
                checked += 1
                problems = check(path, line, dep, version, found)
                errors += problems
                if not problems:
                    print(f"ok {path}:{line} {dep} {version}")
    for error in errors:
        print(f"FAIL {error}")
    print(f"{checked} pins with checksums checked, {len(errors)} problems.")
    if not checked:
        print("FAIL no pins found - has the comment format changed?")
        return 1
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
