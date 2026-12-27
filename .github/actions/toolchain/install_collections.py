"""
Install the collections of requirements.yml, through the cache if there is one.

requirements.yml names every collection by the clone URL and the
release tag of its GitHub repository. Without ARTIFACT_KEEPER_URL -
on GitHub - that file is installed as it is.

roles/forgejo_runner sets ARTIFACT_KEEPER_URL for every job. git
cannot go through Artifact Keeper, so there each entry is replaced by
the archive GitHub makes of the same tag, fetched from Artifact
Keeper's `github` repository. It asks GitHub once and keeps the
archive, so later jobs need neither GitHub nor Galaxy. There is no way
around the cache: if it does not answer, or does not have a tag and
cannot get it, the job fails and says which one.

Run by the toolchain action, with ansible-galaxy and PyYAML from .venv:

  python .github/actions/toolchain/install_collections.py
"""

import json
import os
import re
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

import yaml

REQUIREMENTS = Path("requirements.yml")
GITHUB = re.compile(r"^https://github\.com/(?P<repo>[\w.-]+/[\w.-]+?)(\.git)?$")
ATTEMPTS = 3


def archive_url(cache: str, entry: dict) -> str | None:
    """Return where the cache has this entry, None if it is not from GitHub."""
    match = GITHUB.match(entry["name"])
    if entry.get("type") != "git" or not match:
        return None
    # refs/tags/, so that a branch of the same name is never taken.
    return (
        f"{cache.rstrip('/')}/api/v1/repositories/github/download/"
        f"{match['repo']}/tar.gz/refs/tags/{entry['version']}"
    )


def fetch(url: str, target: Path) -> None:
    """Download a URL, trying again after a server error."""
    if not url.startswith("https://"):
        raise ValueError(f"not an https URL: {url}")
    for attempt in range(1, ATTEMPTS + 1):
        try:
            with urllib.request.urlopen(  # noqa: S310 - https only
                url, timeout=120
            ) as response:
                target.write_bytes(response.read())
            return
        except (urllib.error.URLError, TimeoutError) as error:
            missing = isinstance(error, urllib.error.HTTPError) and error.code == 404
            if missing or attempt == ATTEMPTS:
                raise SystemExit(f"{url}: {error}") from error
            time.sleep(2 * attempt)


def unpack(archive: Path, target: Path) -> Path:
    """Unpack GitHub's archive and return the one folder in it."""
    with tarfile.open(archive) as tar:
        tar.extractall(target, filter="data")
    (folder,) = target.iterdir()
    return folder


def from_cache(cache: str, entries: list[dict], work: Path) -> list[dict]:
    """Fetch what the cache can hold and name the local folders instead."""
    local = []
    for number, entry in enumerate(entries):
        url = archive_url(cache, entry)
        if url is None:
            local.append(entry)
            continue
        print(f"Fetching {url}", flush=True)
        archive = work / f"{number}.tar.gz"
        fetch(url, archive)
        folder = unpack(archive, work / str(number))
        local.append({"name": str(folder), "type": "dir"})
    return local


def install(requirements: Path) -> int:
    """
    Run ansible-galaxy.

    --no-cache: every job starts in a fresh container, so Galaxy's
    server response cache never has anything to reuse, and it is what
    failed: "Missing expected 'results' in ansible-galaxy cache",
    Molecule (users) on main on 2026-12-05 and Molecule (apt) on #230
    the same night, each in one job while the identical install passed
    in the others. ansible-galaxy's own message names this flag as the
    workaround.
    """
    return subprocess.run(  # noqa: S603 - no shell
        [
            str(Path(sys.executable).parent / "ansible-galaxy"),
            "collection",
            "install",
            "--no-cache",
            "--requirements-file",
            str(requirements),
        ],
        check=False,
    ).returncode


def main() -> int:
    """Install from the cache if the runner names one, else from GitHub."""
    cache = os.environ.get("ARTIFACT_KEEPER_URL", "")
    if not cache:
        return install(REQUIREMENTS)
    entries = yaml.safe_load(REQUIREMENTS.read_text())["collections"]
    with tempfile.TemporaryDirectory() as name:
        work = Path(name)
        local = work / "requirements.yml"
        # JSON is YAML.
        local.write_text(json.dumps({"collections": from_cache(cache, entries, work)}))
        return install(local)


if __name__ == "__main__":
    sys.exit(main())
