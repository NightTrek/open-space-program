"""Tests for the offline registry comparison tool."""
from __future__ import annotations

import json
from pathlib import Path
import tempfile
import unittest

from registry_diff import compare, load_snapshot


class RegistryDiffTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.old = self.root / "old.json"
        self.new = self.root / "new.json"

    def tearDown(self):
        self.temp.cleanup()

    def write_export(self, path, suites, revision):
        path.write_text(json.dumps({"registry": revision, "suites": suites}), encoding="utf-8")

    @staticmethod
    def suite(script="sandbox_day.gd", phases=None, rendered=None, screenshots=None):
        return {
            "manifest": "sandbox/sandbox.json",
            "script": script,
            "phases": phases or {"sandbox_day": 4},
            "rendered": rendered or ["SANDBOX.ready"],
            "screenshots": screenshots or {"SANDBOX.ready": "sandbox.png"},
        }

    def test_identical_exports_are_explicitly_identical(self):
        suites = {"sandbox": self.suite()}
        self.write_export(self.old, suites, "a")
        self.write_export(self.new, suites, "a")
        result = compare(load_snapshot(self.old), load_snapshot(self.new))
        self.assertTrue(result["identical"])
        self.assertEqual(result["added"], [])
        self.assertEqual(result["removed"], [])
        self.assertEqual(result["changed"], [])

    def test_added_removed_and_changed_suites_are_separated(self):
        self.write_export(self.old, {"old": self.suite()}, "a")
        changed = self.suite(phases={"sandbox_day": 5, "capture": 2})
        self.write_export(self.new, {"old": changed, "new": self.suite(script="flight.gd")}, "b")
        result = compare(load_snapshot(self.old), load_snapshot(self.new))
        self.assertEqual(result["added"], ["new"])
        self.assertEqual(result["removed"], [])
        self.assertEqual(result["changed"][0]["suite"], "old")
        self.assertIn("phases", result["changed"][0]["differences"])
        self.assertEqual(result["before_revision"], "a")
        self.assertEqual(result["after_revision"], "b")

    def test_removed_suite_is_reported(self):
        self.write_export(self.old, {"old": self.suite(), "gone": self.suite()}, "a")
        self.write_export(self.new, {"old": self.suite()}, "b")
        result = compare(load_snapshot(self.old), load_snapshot(self.new))
        self.assertEqual(result["removed"], ["gone"])

    def test_invalid_export_reports_missing_fields(self):
        self.old.write_text(json.dumps({"suites": {"bad": {"script": "x"}}}), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "missing"):
            load_snapshot(self.old)


if __name__ == "__main__":
    unittest.main()
