"""Exercise the optional live viewer with real check assembly and a synthetic engine."""
from contextlib import redirect_stderr, redirect_stdout
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch

import check
from first_failure import summarize
import live_check
from suites import Registry


def output(phase, ok=True):
    # A child can print arbitrary console lines or supply its own case name.
    case = {"ok": ok, "id": "private-" + phase, "phase": "decoy"}
    return subprocess.CompletedProcess([], 0, "decoy: 0 checks FAILED (0.01 s)\nCASE "
                                       + json.dumps(case) + "\nDONE 1\n")


class LiveCheck(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        tests = self.root / "tests"
        (tests / "suites").mkdir(parents=True)
        for i, (name, phases) in enumerate([("beacon", ["listen"]), ("tug", ["launch", "orbit"])]):
            manifest = dict(suite=name, order=i, script=name + ".gd",
                            phases=[dict(id=p, checks=1) for p in phases])
            (tests / "suites" / (name + ".json")).write_text(json.dumps(manifest))
            (tests / (name + ".gd")).touch()
        self.registry = Registry.read(tests)
        self.report = self.root / "private-results.json"
        self.hints = io.StringIO()
        self.logs = io.StringIO()

    def run_check(self, engine, *args, cli=live_check.main):
        with (
            patch.object(check, "ROOT", self.root), patch.object(check, "REGISTRY", self.registry),
            patch.object(check.subprocess, "check_output", return_value="4.7.2.stable"),
            patch.object(check.subprocess, "run", side_effect=engine),
            redirect_stdout(self.hints), redirect_stderr(self.logs),
        ):
            status = cli(["--report", str(self.report), *args])
        return status, json.loads(self.report.read_text())

    def hint(self):
        hint = json.loads(self.hints.getvalue())
        command, separator, name = hint["command"].partition(" --report ")
        self.assertTrue(separator)
        self.assertRegex(name, r"^reports/rerun-[0-9a-f]{32}\.json$")
        return dict(hint, command=command)

    def test_concurrent_observation_precedes_completion_and_registry_order(self):
        observed = threading.Event()

        class Sink(io.StringIO):
            def flush(sink):
                super().flush()
                observed.set()

        self.hints = Sink()

        def engine(command, **_):
            phase = command[-1]
            if phase == "listen":
                self.assertTrue(observed.wait(timeout=10))
            if phase == "orbit":
                self.assertTrue(observed.is_set())
                self.assertFalse(self.report.exists())
            return output(phase, ok=phase == "orbit")

        code, report = self.run_check(engine, "--jobs", "2", "--phase-timeout", "0")
        self.assertEqual(code, 1)
        self.assertEqual(self.hint(), {
            "event": "phase_failure", "mode": "headless", "phase": "launch", "suite": "tug",
            "command": "python3 tools/check.py --suite tug --phase-timeout 0"})
        self.assertIn("private-launch", self.logs.getvalue())
        self.assertEqual(list(report["phase_counts"]), ["listen", "launch", "orbit"])
        self.assertEqual([err["phase"] for err in report["errors"]], ["listen", "launch"])
        saved = summarize([self.report], self.registry)
        self.assertEqual(saved["first_failure"]["phase"], "listen")

    def test_success_and_console_lookalikes_produce_no_hint(self):
        code, report = self.run_check(lambda cmd, **_: output(cmd[-1]), "--suite", "tug")
        self.assertEqual((code, report["ok"], self.hints.getvalue()), (0, True, ""))
        self.assertEqual(report["phase_counts"], dict(launch=1, orbit=1))

    def test_timeout_preserves_scope_and_continues_the_journey(self):
        def engine(cmd, **_):
            if cmd[-1] == "launch":
                raise subprocess.TimeoutExpired(cmd, 3, output=b"private timeout line")
            return output(cmd[-1])

        code, report = self.run_check(engine, "--suite", "tug", "--phase-timeout", "3", "--rendered")
        self.assertEqual(code, 1)
        self.assertEqual(report["phase_counts"], dict(launch=0, orbit=1))
        self.assertEqual(self.hint(), {
            "event": "phase_failure", "mode": "rendered", "phase": "launch", "suite": "tug",
            "command": "python3 tools/check.py --suite tug --rendered --phase-timeout 3.0"})

    def test_rendered_capture_failure_names_the_suite(self):
        with patch("check.collect_images", side_effect=ValueError("private image name")):
            code, report = self.run_check(lambda cmd, **_: output(cmd[-1]), "--rendered", "--suite", "tug")
        self.assertEqual((code, report["ok"]), (1, False))
        self.assertEqual(self.hint(), {
            "event": "capture_failure", "mode": "rendered", "phase": None, "suite": "tug",
            "command": "python3 tools/check.py --suite tug --rendered"})

    def test_shard_uses_the_registered_assignment_even_for_malformed_output(self):
        def engine(cmd, **_):
            return subprocess.CompletedProcess(cmd, 0, "CASE private-malformed\n")

        code, report = self.run_check(engine, "--shard", "1/2")
        self.assertEqual((code, report["shard"]), (1, {"number": 1, "total": 2}))
        hint = json.loads(self.hints.getvalue())
        self.assertEqual((hint["suite"], hint["phase"]), ("tug", "launch"))
        self.assertNotIn("private", self.hints.getvalue())

    def test_failure_outside_a_phase_does_not_invent_a_rerun(self):
        with patch("check.validate_run", side_effect=ValueError("private problem")):
            code, report = self.run_check(lambda cmd, **_: output(cmd[-1]))
        self.assertEqual((code, report["ok"], self.hints.getvalue()), (1, False, ""))
        self.assertIn("private problem", self.logs.getvalue())

    def test_disconnected_viewer_does_not_stop_later_phases(self):
        class Disconnected(io.StringIO):
            def write(self, text):
                raise BrokenPipeError("private pipe")

        self.hints = Disconnected()
        code, report = self.run_check(lambda cmd, **_: output(cmd[-1], False))
        self.assertEqual(code, 1)
        self.assertEqual(len(report["errors"]), 3)
        self.assertEqual(report["phase_counts"], dict(listen=1, launch=1, orbit=1))
        self.assertNotIn("private pipe", self.logs.getvalue())

    def test_new_reports_for_the_attempt_and_its_focused_rerun(self):
        def attempt(*args):
            with (
                patch.object(check, "ROOT", self.root), patch.object(check, "REGISTRY", self.registry),
                patch.object(check.subprocess, "check_output", return_value="4.7.2.stable"),
                patch.object(check.subprocess, "run", side_effect=lambda cmd, **_: output(cmd[-1], False)),
                redirect_stdout(io.StringIO()) as events, redirect_stderr(io.StringIO()),
            ):
                self.assertEqual(live_check.main(["--suite", "tug", *args]), 1)
            return json.loads(events.getvalue())["command"].split()[-1]

        first = attempt()
        second = attempt()
        reports = list((self.root / "reports").glob("live-*.json"))
        self.assertEqual(len(reports), 2)
        self.assertNotEqual(first, second)
        for retry in (first, second):
            self.assertRegex(retry, r"^reports/rerun-[0-9a-f]{32}\.json$")
            self.assertFalse((self.root / retry).exists())
        self.assertTrue(all(not json.loads(p.read_bytes())["ok"] for p in reports))

    @unittest.skipUnless(os.name == "posix", "POSIX pipe semantics")
    def test_closed_pipe_keeps_the_failure_status_at_python_shutdown(self):
        script = ("import check, live_check, sys\n"
                  "phase = next(iter(check.REGISTRY.owner))\n"
                  "live_check.FirstObserved(sys.stdout)(phase, False, None)\n"
                  "sys.exit(1)\n")
        read, write = os.pipe()
        os.close(read)
        with os.fdopen(write, "wb") as target:
            p = subprocess.run([sys.executable, "-B", "-c", script], cwd=Path(__file__).parent,
                               stdout=target, stderr=subprocess.PIPE, text=True)
        self.assertEqual(p.returncode, 1, p.stderr)
        self.assertIn("Verification continues", p.stderr)

    @unittest.skipUnless(os.name == "posix", "POSIX pipe semantics")
    def test_full_pipe_cannot_block_the_worker_or_change_descriptor_mode(self):
        read, write = os.pipe()
        self.addCleanup(os.close, read)
        with os.fdopen(write, "w") as stream:
            os.set_blocking(write, False)
            with self.assertRaises(BlockingIOError):
                while True:
                    os.write(write, b"f" * 4096)
            os.set_blocking(write, True)
            real_write = os.write

            def checked(fd, data):
                # If the protection regresses, fail before a blocking write.
                self.assertFalse(os.get_blocking(fd))
                return real_write(fd, data)

            with (
                patch.object(stream, "write", side_effect=AssertionError("Buffered pipe write")),
                patch("os.write", side_effect=checked) as sender, redirect_stderr(self.logs),
            ):
                live_check.FirstObserved(stream)(next(iter(check.REGISTRY.owner)), False, None)
            sender.assert_called_once()
            self.assertTrue(os.get_blocking(write))
        self.assertIn("Verification continues", self.logs.getvalue())

    def test_listing_keeps_the_normal_machine_readable_output(self):
        results = []
        for cli in (check.main, live_check.main):
            with (
                patch.object(check, "ROOT", self.root), patch.object(check, "REGISTRY", self.registry),
                patch.object(check.subprocess, "run") as process, redirect_stdout(io.StringIO()) as events,
            ):
                self.assertEqual(cli(["--list-suites"]), 0)
                process.assert_not_called()
                results.append(json.loads(events.getvalue()))
        self.assertEqual(results[0], results[1])
        self.assertEqual(results[0]["registry"], self.registry.revision)

    def test_multiple_failures_keep_the_complete_original_report(self):
        def engine(cmd, **_):
            phase = cmd[-1]
            if phase == "launch":
                line = 'CASE {"ok":true,"id":"private-duplicate"}\n'
                return subprocess.CompletedProcess(cmd, 0, line * 2 + "DONE 2\n")
            return output(phase, ok=phase != "orbit")

        reports = []
        for cli in (check.main, live_check.main):
            self.hints = io.StringIO()
            status, report = self.run_check(engine, "--suite", "tug", cli=cli)
            self.assertEqual(status, 1)
            del report["durations_s"]
            reports.append(report)
        self.assertEqual(reports[0], reports[1])
        self.assertEqual([x["phase"] for x in reports[1]["errors"]], ["launch", "orbit"])
        self.assertEqual(self.hint()["phase"], "launch")
        self.assertNotIn("private", self.hints.getvalue())

    def test_original_entry_point_keeps_its_progress_stream(self):
        code, report = self.run_check(lambda cmd, **_: output(cmd[-1]), "--suite", "tug", cli=check.main)
        self.assertEqual((code, report["ok"], self.logs.getvalue()), (0, True, ""))
        self.assertIn("Starting launch in tug.gd", self.hints.getvalue())


if __name__ == "__main__":
    unittest.main()
