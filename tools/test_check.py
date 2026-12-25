"""Verification diagnostics and partial-run isolation."""
import unittest
import subprocess
import tempfile
import threading
from pathlib import Path
from unittest.mock import patch

import check


class Evidence(unittest.TestCase):
    def test_parallel_journeys_share_saves_only_within_their_script(self):
        names = ["manifest", "assemble", "transit", "recover"]
        phases = {name: 1 for name in names}
        homes = {}
        pair = threading.Barrier(2)

        def fake(command, **kwargs):
            name = command[-1]
            where = Path(kwargs["env"]["XDG_DATA_HOME"])
            homes[name] = where
            marker = where / "save"
            if name in names[:2]:
                marker.write_text(name)
                pair.wait(timeout=10)
            else:
                self.assertEqual(marker.read_text(), names[names.index(name) - 2])
            return subprocess.CompletedProcess(command, 0,
                'CASE {"ok":true,"id":"' + name + '"}\nDONE 1\n')

        with tempfile.TemporaryDirectory() as home, patch("check.subprocess.run", side_effect=fake), patch("check.print"):
            rows = check.execute(phases, ["--headless"], home, 2, None)
            self.assertEqual(list(rows), names)
            self.assertEqual(homes["manifest"], homes["transit"])
            self.assertNotEqual(homes["manifest"], homes["assemble"])
            self.assertTrue(all(not row.get("errors") for row in rows.values()))

    def test_fault_keeps_the_rest_of_the_evidence(self):
        phases = {"flight": 1, "yard": 1, "trade": 1}
        def fake(command, **kwargs):
            if command[-1] == "flight":
                raise subprocess.TimeoutExpired(command, 2, output=b"SCRIPT ERROR: failure during a burn")
            return subprocess.CompletedProcess(command, 0, 'CASE {"ok":true,"id":"cargo"}\nDONE 1\n')

        with tempfile.TemporaryDirectory() as home, patch("check.subprocess.run", side_effect=fake), patch("check.print"):
            results = check.execute(phases, ["--headless"], home, 2, 2)
            self.assertIn("failure during a burn", results["flight"]["errors"][0]["log"])
            self.assertEqual(results["trade"]["cases"][0]["phase"], "trade")
            self.assertEqual(results["yard"]["errors"], [])

    def test_journeys_have_distinct_phases(self):
        used = set(check.INTEGRATION) | set(check.STANDALONE)
        for group, phases in check.JOURNEYS.items():
            self.assertFalse(used.intersection(phases), group)
            self.assertEqual(list(check.selected_phases(group)), list(phases))
            used.update(phases)

    def test_timeout_keeps_engine_failure(self):
        stop = subprocess.TimeoutExpired(["godot", "script"], 45, output=b"SCRIPT ERROR: missing state\n")
        diagnostic = check.timeout_failure("unload", stop)
        self.assertEqual(diagnostic["phase"], "unload")
        self.assertIn("SCRIPT ERROR: missing state", diagnostic["log"])
        self.assertIn("timed out", diagnostic["problems"][0])
        self.assertEqual(check.timeout_failure("plot", subprocess.TimeoutExpired(["godot"], 45))["log"], "")

    def test_duplicates(self):
        rows = [{"id": "cash", "ok": True}, {"id": "cash", "ok": True}]
        self.assertIn("duplicate id cash", check.diagnose(rows, 2, 0, "DONE 2\n"))

    def test_errors(self):
        good = [{"id": "cash", "ok": True}]
        self.assertEqual([], check.diagnose(good, 1, 0, "DONE 1\n"))
        for minimum, code, output in [(2, 0, "DONE 1"), (1, 1, "DONE 1"), (1, 0, "DONE 0"),
                                      (1, 0, "ERROR: arithmetic\nDONE 1")]:
            with self.subTest(output=output):
                self.assertTrue(check.diagnose(good, minimum, code, output))
        self.assertTrue(check.diagnose([{"id": "bad", "ok": False}], 1, 0, "DONE 1\n"))

    def test_focused(self):
        self.assertEqual(list(check.selected_phases("dispatch")),
                         ["manifest", "transit", "berth", "unload", "return_trip"])
        self.assertEqual(list(check.selected_phases("flight")), ["flight"])
        self.assertNotEqual(check.report_file(True, "flight"), check.report_file(True, None))
        self.assertEqual(check.selected_phases(None), check.PHASES)
        self.assertIn("PROGRAM.render.transfer", check.required_images("transfers"))
        self.assertNotIn("PROGRAM.render.shipyard", check.required_images("transfers"))
        self.assertIn("PROGRAM.render.shipyard", check.required_images(None))

    def test_unsafe_selection(self):
        for unknown in ("../../outside", "missing", "return_trip"):
            with self.assertRaises(ValueError):
                check.selected_phases(unknown)

    def test_bench(self):
        self.assertEqual(check.selected_phases("bench"), {"bench": 1})
        self.assertIn("RENDER.receipt", check.required_images("suite"))


if __name__ == "__main__":
    unittest.main()
