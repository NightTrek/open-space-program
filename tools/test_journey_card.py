"""Verify offline plans against real journey declarations and a partial checkout."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from journey_card import card, readable

SCRIPT = Path(__file__).with_name("journey_card.py").resolve()


class JourneyCardTests(unittest.TestCase):
    def sandbox_phases(self):
        manifest = SCRIPT.parents[1] / "tests/suites/sandbox/sandbox_day.json"
        return json.loads(manifest.read_text(encoding="utf-8"))["phases"]


    def cli(self, *args, env=None):
        return subprocess.run([sys.executable, "-B", SCRIPT, *args], env=env or {},
                              capture_output=True, text=True)

    def test_sandbox_day_without_engine(self):
        with tempfile.TemporaryDirectory() as home:
            fake = Path(home) / "should not run"
            fake.write_text('#!/bin/sh\n: > "$0.called"\nexit 1\n')
            fake.chmod(0o700)
            result = self.cli("sandbox_day", "--json", env={"GODOT": str(fake)})
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertFalse(Path(str(fake) + ".called").exists())
            self.assertNotIn(home, result.stdout)
        self.assertEqual(result.stdout, self.cli("--suite", "sandbox_day", "--json").stdout)
        plan = json.loads(result.stdout)
        self.assertEqual(plan["status"], "planned")
        self.assertEqual(plan["script"], "tests/sandbox_day.gd")
        self.assertEqual(plan["manifest"], "tests/suites/sandbox/sandbox_day.json")
        self.assertIn("assembly, launch, staging", plan["description"])
        self.assertEqual([o["id"] for o in plan["owners"]], ["sandbox"])
        phases = self.sandbox_phases()
        self.assertEqual([p["id"] for p in phases],
                         ["sandbox_start", "sandbox_launch", "sandbox_orbit", "sandbox_backup"])
        self.assertEqual(plan["minimum_checks"], sum(p["checks"] for p in phases))
        self.assertEqual([(p["id"], p["minimum_checks"]) for p in plan["phases"]],
                         [(p["id"], p["checks"]) for p in phases])
        self.assertTrue(plan["shared_profile"])
        self.assertEqual(plan["commands"], {"headless": "python3 tools/check.py --suite sandbox_day",
                                            "rendered": "python3 tools/check.py --suite sandbox_day --rendered"})
        self.assertEqual(len(plan["screenshots"]), 4)
        self.assertIn({"case": "PROGRAM.render.sandbox_start", "preview": False,
                       "path": "reports/rendered-sandbox_day.images/sandbox_start.png"}, plan["screenshots"])
        self.assertEqual(plan["rendered_observations"], [])

    def test_readable_plan(self):
        result = self.cli("sandbox_day")
        self.assertEqual(result.returncode, 0, result.stderr)
        total = sum(p["checks"] for p in self.sandbox_phases())
        for value in ("Planned", f"Minimum {total} ", "shared", "sandbox_backup", "Sandbox",
                      "sandbox_release.png", "python3 tools/check.py --suite sandbox_day --rendered"):
            self.assertIn(value, result.stdout)
        self.assertNotIn("passed", result.stdout.lower())

    def test_four_process_fixture(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            directory = root / "tests/suites/example"
            directory.mkdir(parents=True)
            phases = [{"id": name, "checks": checks} for name, checks in
                      [("start", 74), ("launch", 18), ("orbit", 22), ("backup", 18)]]
            record = {"suite": "trip", "script": "probe.gd", "phases": phases}
            (directory / "trip.json").write_text(json.dumps(record))
            (root / "tests/probe.gd").write_text("extends SceneTree\n")
            plan = card("trip", root)
            self.assertEqual(plan["minimum_checks"], 132)
            self.assertIn("Minimum 132 checks", readable(plan))
            self.assertEqual([(p["id"], p["minimum_checks"]) for p in plan["phases"]],
                             [("start", 74), ("launch", 18), ("orbit", 22), ("backup", 18)])

    def test_numerical_suite_and_multiple_domains(self):
        plan = card("descent_root")
        self.assertEqual(plan["script"], "tests/descent/contact_root.gd")
        self.assertEqual(plan["minimum_checks"], 16)
        self.assertEqual(plan["screenshots"], [])
        self.assertEqual(plan["rendered_observations"], [])
        self.assertFalse(plan["shared_profile"])
        self.assertEqual([o["id"] for o in card("surface_reading")["owners"]], ["dynamics", "studios"])

    def test_rendered_observations_and_preview_images(self):
        plan = card("site_displays")
        self.assertEqual(plan["screenshots"], [])
        self.assertEqual(plan["rendered_observations"],
                         ["PROJ.chart.drawn", "PROJ.chart.identical", "PROJ.chart.turned"])
        self.assertEqual(plan["minimum_checks"], 28)
        previews = card("relay_ui")["screenshots"]
        self.assertEqual(len(previews), 6)
        self.assertTrue(all(image["preview"] for image in previews))

    def test_screenshot_cases_are_listed_only_once(self):
        plan = card("assembly_day")
        self.assertEqual(plan["minimum_checks"], 122)
        self.assertEqual(len(plan["rendered_observations"]), 9)
        self.assertEqual(len(plan["screenshots"]), 3)
        for image in plan["screenshots"]:
            self.assertNotIn(image["case"], plan["rendered_observations"])

    def test_bench_includes_a_separate_cold_workload(self):
        plan = card("bench")
        text = readable(plan)
        self.assertIn("1 registered phase", text)
        self.assertNotIn("One process", text)
        self.assertIn("bench/run.gd -- --smoke", text)
        self.assertIn("unsupported", text)
        self.assertIn("frame_ms", text)
        self.assertEqual(plan["workloads"], [{
            "script": "bench/run.gd", "args": ["--smoke"], "report": "berth",
            "headless": "unsupported", "rendered": "smoke"
        }])
        self.assertEqual(plan["minimum_checks"], 1)
        self.assertEqual(card("descent_root")["workloads"], [])
        self.assertEqual(card("sandbox_day")["workloads"], [])

    def test_unknown_suite(self):
        result = self.cli("no_such_suite", "--json")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")
        self.assertIn("no_such_suite", result.stderr)
        self.assertIn("python3 tools/check.py --list-suites", result.stderr)
        self.assertNotIn("Traceback", result.stderr)

    def test_unmapped_script_and_old_report_do_not_imply_results(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            directory = root / "tests/suites/example"
            directory.mkdir(parents=True)
            record = {"suite": "orphan", "script": "probe.gd", "phases": [{"id": "test_orbit", "checks": 3}]}
            (directory / "sample.json").write_text(json.dumps(record))
            script = root / "tests/probe.gd"
            script.write_text("extends SceneTree\n")
            (root / "reports").mkdir()
            (root / "reports/checks-orphan.json").write_text('{"ok": true}')
            plan = card("orphan", root)
            self.assertEqual(plan["owners"], [])
            self.assertEqual(plan["status"], "planned")
            self.assertIn("No domain mapping", readable(plan))
            script.unlink()
            with self.assertRaisesRegex(ValueError, "missing test script"):
                card("orphan", root)


if __name__ == "__main__":
    unittest.main()
