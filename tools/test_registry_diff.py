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

    def tree(self, name, filename="sandbox.png", order=1):
        tests = self.root / name
        folder = tests / "suites" / "sandbox"
        folder.mkdir(parents=True)
        manifest = {"suite": "sandbox", "script": "sandbox_day.gd", "order": order,
                    "phases": [{"id": "sandbox_day", "checks": 4}],
                    "screenshots": {"SANDBOX.ready": filename}}
        (folder / "sandbox.json").write_text(json.dumps(manifest), encoding="utf-8")
        (tests / "sandbox_day.gd").write_text("data only, never executed\n", encoding="utf-8")
        return tests

    @staticmethod
    def suite(script="sandbox_day.gd", phases=None, rendered=None, screenshots=None):
        return {
            "manifest": "sandbox/sandbox.json",
            "script": script,
            "phases": phases or {"sandbox_day": 4},
            "rendered": ["SANDBOX.ready"] if rendered is None else rendered,
            "screenshots": {"SANDBOX.ready": "sandbox.png"} if screenshots is None else screenshots,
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

    def test_real_summary_counts_compare_with_detailed_fixture(self):
        detailed = self.suite()
        summary = self.suite(rendered=1, screenshots=1)
        self.write_export(self.old, {"sandbox": detailed}, "a")
        self.write_export(self.new, {"sandbox": summary}, "a")
        result = compare(load_snapshot(self.old), load_snapshot(self.new))
        self.assertTrue(result["identical"])

    def test_equal_counts_cannot_hide_a_renamed_capture(self):
        before = load_snapshot(self.tree("before"))
        after = load_snapshot(self.tree("after", filename="renamed.png"))
        self.assertNotEqual(before["revision"], after["revision"])
        change = compare(before, after)
        self.assertEqual(change["changed"][0]["differences"], ["screenshots"])
        self.assertEqual(change["unresolved"], [])

        # --list-suites keeps a registry revision and two counts, not the IDs or filenames.
        summary = {"sandbox": self.suite(rendered=1, screenshots=1)}
        self.write_export(self.old, summary, before["revision"])
        self.write_export(self.new, summary, after["revision"])
        old, new = load_snapshot(self.old), load_snapshot(self.new)
        self.assertTrue(compare(before, old)["identical"])
        for left, right in ((old, new), (old, after), (before, new)):
            result = compare(left, right)
            self.assertFalse(result["identical"])
            self.assertTrue(result["revision_changed"])
            self.assertEqual(result["changed"], [])
            self.assertEqual(result["unresolved"], [{"suite": "sandbox", "fields": ["evidence", "screenshots"]}])

    def test_missing_revision_is_no_evidence_of_equal_capture_names(self):
        summary = {"sandbox": self.suite(rendered=["SANDBOX.ready"], screenshots=1)}
        self.write_export(self.old, summary, None)
        self.write_export(self.new, summary, None)
        result = compare(load_snapshot(self.old), load_snapshot(self.new))
        self.assertFalse(result["identical"])
        self.assertIsNone(result["revision_changed"])
        self.assertEqual(result["unresolved"], [{"suite": "sandbox", "fields": ["screenshots"]}])

    def test_empty_counts_leave_no_unknown_capture_names(self):
        self.write_export(self.old, {"sandbox": self.suite(rendered=0, screenshots=0)}, None)
        self.write_export(self.new, {"sandbox": self.suite(rendered=[], screenshots={})}, None)
        result = compare(load_snapshot(self.old), load_snapshot(self.new))
        self.assertIsNone(result["revision_changed"])
        self.assertFalse(result["identical"])
        self.assertEqual(result["unresolved"], [])

    def test_summary_without_revision_cannot_certify_phase_ranks(self):
        before = load_snapshot(self.tree("before", order=5))
        self.write_export(self.old, {"sandbox": self.suite()}, None)
        result = compare(before, load_snapshot(self.old))
        self.assertEqual(result["unresolved"], [])
        self.assertFalse(result["identical"])
        self.assertIsNone(result["revision_changed"])
        self.assertEqual(result["changed"], [])

    def test_reordering_a_capture_mapping_does_not_rename_captures(self):
        shots = {"SANDBOX.start": "start.png", "SANDBOX.ready": "ready.png"}
        reversed_shots = dict(reversed(shots.items()))
        for path, mapping in ((self.old, shots), (self.new, reversed_shots)):
            self.write_export(path, {"sandbox": self.suite(rendered=list(mapping), screenshots=mapping)}, "a")
        self.assertTrue(compare(load_snapshot(self.old), load_snapshot(self.new))["identical"])

    def test_different_counts_are_definite_changes(self):
        self.write_export(self.old, {"sandbox": self.suite(rendered=1, screenshots=1)}, "a")
        self.write_export(self.new, {"sandbox": self.suite(rendered=2, screenshots=2)}, "b")
        result = compare(load_snapshot(self.old), load_snapshot(self.new))
        self.assertEqual(result["changed"][0]["differences"], ["evidence", "screenshots"])
        self.assertEqual(result["unresolved"], [])

    def test_directory_checks_script_presence_without_running_it(self):
        tests = self.tree("tests")
        self.assertTrue(compare(load_snapshot(tests), load_snapshot(tests))["identical"])
        (tests / "sandbox_day.gd").unlink()
        with self.assertRaisesRegex(ValueError, "missing test script"):
            load_snapshot(tests)

    def test_directory_phase_order_is_compared_when_available(self):
        before = load_snapshot(self.tree("before", order=1))
        after = load_snapshot(self.tree("after", order=2))
        self.assertEqual(compare(before, after)["changed"][0]["differences"], ["phases"])

    def test_duplicate_export_keys_cannot_hide_an_earlier_suite(self):
        self.old.write_text('{"suites":{"bad":{}},"suites":{}}', encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "duplicate JSON key"):
            load_snapshot(self.old)

    def test_phase_order_changes_are_reported_without_order_metadata(self):
        before = {
            "revision": "a",
            "suites": {
                "sandbox": {
                    "manifest": "sandbox/sandbox.json",
                    "script": "sandbox_day.gd",
                    "phases": [
                        {"id": "prepare", "checks": 1, "order": 1},
                        {"id": "capture", "checks": 2, "order": 2},
                    ],
                    "evidence": ["ready"],
                    "evidence_count": 1,
                    "screenshots": [],
                    "screenshots_count": 0,
                },
            },
        }
        after = json.loads(json.dumps(before))
        after["suites"]["sandbox"]["phases"] = [
            {"id": "capture", "checks": 2, "order": None},
            {"id": "prepare", "checks": 1, "order": None},
        ]
        result = compare(before, after)
        self.assertEqual(result["changed"][0]["differences"], ["phases"])

    def test_negative_summary_counts_are_rejected(self):
        invalid = self.suite(rendered=-1)
        self.write_export(self.old, {"sandbox": invalid}, "a")
        with self.assertRaisesRegex(ValueError, "rendered count"):
            load_snapshot(self.old)

    def test_non_integer_summary_count_is_rejected(self):
        invalid = self.suite(rendered="one")
        self.write_export(self.old, {"sandbox": invalid}, "a")
        with self.assertRaisesRegex(ValueError, "rendered must"):
            load_snapshot(self.old)


if __name__ == "__main__":
    unittest.main()
