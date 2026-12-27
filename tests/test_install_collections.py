"""Tests for the toolchain action's install_collections.py, without the network."""

import importlib.util
import unittest
from pathlib import Path

import yaml

REPO = Path(__file__).parent.parent
SPEC = importlib.util.spec_from_file_location(
    "install_collections", REPO / ".github/actions/toolchain/install_collections.py"
)
install_collections = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(install_collections)

CACHE = "https://artifacts.example.org"


class ArchiveUrl(unittest.TestCase):
    """Which entries go through the cache, and where they are there."""

    def test_tag_of_a_github_repository(self):
        """The archive of the pinned tag, from the `github` repository."""
        entry = {"name": "https://github.com/o/community.x.git", "type": "git", "version": "1.2.3"}
        self.assertEqual(
            install_collections.archive_url(f"{CACHE}/", entry),
            f"{CACHE}/api/v1/repositories/github/download/o/community.x/tar.gz/refs/tags/1.2.3",
        )

    def test_other_sources_are_left_alone(self):
        """A Galaxy name goes to ANSIBLE_GALAXY_SERVER, another host to itself."""
        for entry in (
            {"name": "community.x", "version": "1.2.3"},
            {"name": "https://example.org/o/x.git", "type": "git", "version": "1.2.3"},
        ):
            self.assertIsNone(install_collections.archive_url(CACHE, entry))

    def test_every_pinned_collection_is_cached(self):
        """A new entry the cache cannot hold would bring GitHub or Galaxy back."""
        entries = yaml.safe_load((REPO / "requirements.yml").read_text())["collections"]
        self.assertTrue(entries)
        for entry in entries:
            with self.subTest(entry["name"]):
                self.assertIsNotNone(install_collections.archive_url(CACHE, entry))


if __name__ == "__main__":
    unittest.main()
