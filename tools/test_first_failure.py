"""Offline regression tests for summaries of saved check.py reports."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from first_failure import summarize
from suites import Registry, Shard


class FirstFailureTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        suites = self.root / "suites"
        suites.mkdir()
        # The heavier journey goes to worker one but follows radio in report order.
        for name, order, phases in [("radio", 0, ["listen"]),
                                    ("tug", 1, ["launch", "orbit", "dock", "return"])]:
            row = {"suite": name, "script": name + ".gd", "order": order,
                   "phases": [{"id": phase, "checks": 1} for phase in phases]}
            if name == "radio":
                row["screenshots"] = {"listen.ready": "listen.png"}
            (suites / (name + ".json")).write_text(json.dumps(row))
        self.registry = Registry.read(self.root, must_exist=False)
        self.tug = self.report("launch", "orbit", "dock", "return", worker=1)
        self.radio = self.report("listen", worker=2)

    def report(self, *phases, worker=None):
        row = {"suite": "all", "registry": self.registry.revision, "engine": "4.7.2.stable",
               "ok": True, "errors": [], "screenshots": {}, "rendered": False,
               "phase_counts": dict.fromkeys(phases, 1), "durations_s": dict.fromkeys(phases, 0.1),
               "cases": [{"phase": name, "id": name + ".ready", "ok": True} for name in phases]}
        if worker:
            row["shard"] = Shard(worker, 2).record()
        return row

    def summary(self, *reports):
        paths = []
        for i, report in enumerate(reports):
            path = self.root / f"private-report-{i}.json"
            path.write_text(report if isinstance(report, str) else json.dumps(report))
            paths.append(path)
        result = summarize(paths, self.registry)
        self.assertEqual(result, summarize(reversed(paths), self.registry))
        self.assertNotIn("private", json.dumps(result))
        return result

    def test_failed_phase_skipped_dependents_and_unrelated_success(self):
        # The worker stopped after orbit. Absence of the save consumers is
        # missing evidence, not proof either one failed.
        stopped = self.report("launch", "orbit", worker=1)
        stopped.update(ok=False, errors=[{"phase": "orbit", "problems": ["exit code 1"]}])
        result = self.summary(stopped, self.radio)
        self.assertEqual(result["status"], "failure")
        self.assertEqual(result["first_failure"], {
            "suite": "tug", "phase": "orbit", "command": "python3 tools/check.py --suite tug"})
        self.assertEqual(result["missing_phases"], ["dock", "return"])
        self.assertEqual(result["missing_shards"], 0)

    def test_registry_order_over_error_case_and_completion_order(self):
        self.tug.update(ok=False, errors=[{"phase": "return"}, {"phase": "dock"}])
        self.tug["cases"][1]["ok"] = False
        self.tug["cases"].reverse()
        result = self.summary(self.tug, self.radio)
        self.assertEqual(result["first_failure"]["phase"], "orbit")
        self.assertFalse(result["timing_ambiguous"])
        self.radio.update(ok=False, errors=[{"phase": "listen"}])
        self.radio["durations_s"]["listen"] = 100
        result = self.summary(self.radio, self.tug)
        self.assertEqual(result["first_failure"]["phase"], "listen")
        self.assertTrue(result["timing_ambiguous"])
        self.assertEqual(result["order"], "registry")

    def test_focused_rendered_reproduction_ignores_free_text(self):
        row = self.report("listen")
        row.update(ok=False, suite="radio", rendered=True, log="private terminal output",
                   errors=[{"phase": "listen", "suite": "tug", "command": "$(private-command)",
                            "log": "private log", "problems": [r"C:\Users\private\run"]}])
        row["cases"][0].update(id="private-id", expected="/home/private", actual="private-file")
        result = self.summary(row)
        self.assertEqual(result["first_failure"], {
            "suite": "radio", "phase": "listen", "command": "python3 tools/check.py --suite radio --rendered"})
        self.assertEqual(result["missing_phases"], [])
        self.assertIn("missing rendered evidence for radio", result["issues"])

    def test_bad_image_index_never_supplies_a_path(self):
        row = self.report("listen") | {"suite": "radio", "rendered": True}
        row["screenshots"] = {"listen.ready": {"file": "/private/image.png"}}
        result = self.summary(row)
        self.assertEqual(result["status"], "incomplete")
        self.assertIn("missing rendered evidence for radio", result["issues"])

    def test_rendered_workers_require_complete_image_metadata_without_opening_images(self):
        image = {"file": "listen.png", "bytes": 90, "width": 1, "height": 2, "sha256": "0a" * 32}
        self.tug.update(rendered=True)
        self.radio.update(rendered=True, screenshots={"listen.ready": image})
        bad = [{"file": "listen.png"}, image | {"extra": "private"}, image | {"file": "/private/listen.png"}]
        bad.extend({k: v for k, v in image.items() if k != field} for field in image)
        bad.extend(image | {key: value} for key in ("bytes", "width", "height")
                   for value in (0, -1, True, 1.0, "1", None))
        bad.extend(image | {"sha256": value} for value in
                   (None, "0" * 63, "0" * 65, "G" * 64, "A" * 64, "0" * 64 + "\n"))
        with patch.object(Path, "read_bytes", side_effect=AssertionError("unexpected image read")):
            self.assertEqual(self.summary(self.tug, self.radio)["status"], "no_failure_reported")
            for record in bad:
                with self.subTest(record=record):
                    self.radio["screenshots"]["listen.ready"] = record
                    result = self.summary(self.tug, self.radio)
                    self.assertEqual(result["status"], "incomplete")
                    self.assertIn("missing rendered evidence for radio", result["issues"])

    def test_failed_worker_preserves_failure_and_reports_bad_duration_and_duplicate_case(self):
        self.tug.update(ok=False, errors=[{"phase": "dock"}])
        self.tug["cases"][0]["id"] = "private-case"
        self.tug["cases"].append(self.tug["cases"][0].copy())
        for duration in (None, False, -1, "1", 10 ** 400):
            with self.subTest(duration=duration):
                self.tug["durations_s"]["orbit"] = duration
                result = self.summary(self.tug, self.radio)
                self.assertEqual(result["status"], "failure")
                self.assertEqual(result["first_failure"]["phase"], "dock")
                self.assertIn("duplicate case ID", result["issues"])
                self.assertIn("missing or invalid phase duration", result["issues"])
                self.assertEqual(result["missing_phases"], ["launch", "orbit"])

    def test_complete_scoped_and_incomplete_success_reports(self):
        complete = self.report(*self.registry.phases)
        for row in [complete, complete | {"shards": 2}]:
            self.assertEqual(self.summary(row)["status"], "no_failure_reported")
        result = self.summary(self.radio, self.tug)
        self.assertEqual(result["status"], "no_failure_reported")
        self.assertIsNone(result["first_failure"])
        self.assertEqual(result["issues"], [])
        focused = self.summary(self.report("listen") | {"suite": "radio"})
        self.assertEqual(focused["scope"], "focused")
        self.assertEqual(focused["status"], "no_failure_reported")
        single = self.summary(self.tug)
        self.assertEqual(single["status"], "incomplete")
        self.assertEqual(single["missing_shards"], 1)
        self.assertEqual(single["missing_phases"], ["listen"])
        self.assertEqual(self.summary(self.report("listen"))["status"], "incomplete")

    def test_duplicate_or_incompatible_workers_are_never_a_clean_result(self):
        result = self.summary(self.tug, self.radio, self.radio)
        self.assertIn("duplicate shard", result["issues"])
        self.assertEqual(result["status"], "incomplete")
        for change in ({"engine": "4.7.2.stable.other"}, {"rendered": True},
                       {"shard": Shard(2, 3).record()}, {"shard": {"number": True, "total": 2}}):
            with self.subTest(change=change):
                self.assertEqual(self.summary(self.tug, self.radio | change)["status"], "incomplete")

    def test_failed_worker_survives_an_incompatible_peer(self):
        self.tug.update(ok=False, errors=[{"phase": "launch"}])
        self.radio.update(rendered=True)
        result = self.summary(self.tug, self.radio)
        self.assertIn("incompatible reports", result["issues"])
        self.assertEqual(result["first_failure"]["command"], "python3 tools/check.py --suite tug")
        missing = self.summary(self.tug)
        self.assertTrue(missing["timing_ambiguous"])
        self.assertEqual(missing["missing_phases"], ["listen"])

    def test_unknown_stale_or_wrongly_assigned_ids_never_supply_commands(self):
        failed = self.tug | {"ok": False, "errors": [{"phase": "launch"}]}
        for change in ({"suite": "tug; private"}, {"registry": "private-revision"},
                       {"errors": [{"phase": "listen"}]}, {"errors": [{"phase": "private-id"}]},
                       {"errors": ["private-message"]}, {"errors": [{"phase": []}]}):
            with self.subTest(change=change):
                result = self.summary(failed | change, self.radio)
                self.assertIsNone(result["first_failure"])
                self.assertTrue(result["issues"])
                self.assertNotEqual(result["status"], "no_failure_reported")
        focused = self.report("listen") | {"suite": "radio; private", "ok": False,
                                           "errors": [{"phase": "listen"}]}
        self.assertIsNone(self.summary(focused)["first_failure"])

    def test_bad_case_does_not_count_as_evidence_in_a_failed_journey(self):
        self.tug.update(ok=False, errors=[{"phase": "dock"}])
        self.tug["cases"][0]["id"] = ["private"]
        result = self.summary(self.tug, self.radio)
        self.assertEqual(result["first_failure"]["phase"], "dock")
        self.assertEqual(result["missing_phases"], ["launch"])

    def test_bad_evidence_does_not_hide_an_observed_failure(self):
        self.radio["cases"][0]["ok"] = False  # Even a contradictory success bit cannot erase a failed case.
        for bad in ("", '{"private":', '{"private":1,"private":2}', "NaN", "[]", {},
                    self.tug | {"errors": None}, self.tug | {"cases": [None]}):
            with self.subTest(bad=bad):
                result = self.summary(bad, self.radio)
                self.assertEqual(result["first_failure"]["phase"], "listen")
                self.assertTrue(result["issues"])

    def test_validate_evidence_instead_of_trusting_success_flag(self):
        for change in ({"cases": []}, {"phase_counts": {}}, {"durations_s": {"listen": -1}},
                       {"ok": 1}, {"ok": False}, {"errors": None}, {"screenshots": None},
                       {"cases": [{"phase": "private-id", "id": "bad", "ok": True}]}):
            with self.subTest(change=change):
                result = self.summary(self.radio | change, self.tug)
                self.assertNotEqual(result["status"], "no_failure_reported")
                self.assertTrue(result["issues"])

    def test_cli_malformed_and_missing_files_are_private(self):
        path = self.root / "private-path.json"
        path.write_text('{"private": 1, "private": 1}')
        cmd = [sys.executable, "-B", Path(__file__).with_name("first_failure.py"),
               path, self.root / "private-missing.json"]
        proc = subprocess.run(cmd, capture_output=True, text=True)
        self.assertNotEqual(proc.returncode, 0)
        self.assertEqual(json.loads(proc.stdout)["status"], "incomplete")
        self.assertNotIn("private", proc.stdout + proc.stderr)
        self.assertNotIn("Traceback", proc.stderr)


if __name__ == "__main__":
    unittest.main()
