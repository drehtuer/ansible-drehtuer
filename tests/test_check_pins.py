"""
Tests for the write mode of check_pins.py.

No network: the upstream table is replaced by a fake one. Run by
`invoke test-static`, or directly:

  python3 -m unittest discover -s tests
"""

import contextlib
import io
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import check_pins

OLD, NEW_A, NEW_B = "0" * 64, "a" * 64, "b" * 64

PINNED = f"""\
app:
  # renovate: datasource=github-releases depName=some/app
  version: "2.0.0"  # moved by Renovate
  checksums:
    amd64: "{OLD}"
    # kept as it is
    arm64: {OLD}
  secret: !vault |
    $ANSIBLE_VAULT;1.1;AES256
other: {OLD}
"""


def fake(version: str) -> tuple[str, dict[str, str]]:
    """Stand in for an upstream checksum file."""
    if version != "2.0.0":
        raise AssertionError(f"unexpected version {version}")
    return "https://example.invalid", {"checksums.amd64": NEW_A, "checksums.arm64": NEW_B}


class WriteMode(unittest.TestCase):
    """`--write` against a repository of one file."""

    def run_write(self, content: str) -> tuple[int, str]:
        """Run --write on one file; return the exit code and the result."""
        check_pins.published.cache_clear()
        with (
            tempfile.TemporaryDirectory() as directory,
            contextlib.chdir(directory),
            mock.patch.dict(check_pins.UPSTREAM, {"some/app": fake}, clear=True),
            contextlib.redirect_stdout(io.StringIO()),
        ):
            os.mkdir("roles")
            path = Path("roles/main.yml")
            path.write_text(content)
            code = check_pins.main(["--write"])
            return code, path.read_text()

    def test_fills_in_only_the_checksums(self) -> None:
        """Quotes, comments and equal text elsewhere are left alone."""
        code, result = self.run_write(PINNED)
        expected = PINNED.replace(f'amd64: "{OLD}"', f'amd64: "{NEW_A}"').replace(
            f"arm64: {OLD}", f"arm64: {NEW_B}"
        )
        self.assertEqual((code, result), (0, expected))

    def test_correct_file_is_untouched(self) -> None:
        """A second run changes nothing."""
        _, once = self.run_write(PINNED)
        self.assertEqual(self.run_write(once), (0, once))

    def test_missing_upstream_entry_fails(self) -> None:
        """A pin the script knows no source for fails and is not changed."""
        content = PINNED.replace("some/app", "unknown/app")
        self.assertEqual(self.run_write(content), (1, content))


if __name__ == "__main__":
    unittest.main()
