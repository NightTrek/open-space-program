"""Verification diagnostics and partial-run isolation."""
import unittest
import subprocess

import check


class Evidence(unittest.TestCase):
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
