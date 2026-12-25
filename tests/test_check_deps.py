"""
Tests for check_deps.py. No network and no OSV-Scanner.

Run by `invoke test-static`, or directly:

  python3 -m unittest discover -s tests
"""

import unittest

import check_deps


def report(*packages: tuple[str, str, list[str]]) -> dict:
    """Build an OSV-Scanner report with one vulnerability per package."""
    return {
        "results": [
            {
                "packages": [
                    {"package": {"name": name, "version": version}, "groups": [{"ids": ids}]}
                    for name, version, ids in packages
                ]
            }
        ]
    }


class Added(unittest.TestCase):
    """What counts as introduced by a branch."""

    def new(self, before: dict, after: dict) -> list[str]:
        """Return the names of the packages reported."""
        found = check_deps.added(check_deps.findings(before), check_deps.findings(after))
        return [name for name, _, _ in found]

    def test_new_vulnerability(self) -> None:
        """A vulnerable version that was not there is reported."""
        self.assertEqual(self.new({"results": None}, report(("a", "1", ["X-1"]))), ["a"])

    def test_known_vulnerability(self) -> None:
        """What the base has already does not count."""
        both = report(("a", "1", ["X-1"]))
        self.assertEqual(self.new(both, both), [])

    def test_update_that_stays_vulnerable(self) -> None:
        """Moving to another version with the same problem adds nothing."""
        self.assertEqual(
            self.new(report(("a", "1", ["X-1"])), report(("a", "2", ["X-1"]), ("b", "1", ["Y-1"]))),
            ["b"],
        )


if __name__ == "__main__":
    unittest.main()
