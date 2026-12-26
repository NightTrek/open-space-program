"""Check standalone evidence and fault controls without Godot, Git or Z3."""
from contextlib import redirect_stdout
from copy import deepcopy
import io
import json
import subprocess
import sys
import unittest
from unittest.mock import Mock, call, patch

import replays
import run

sys.path.insert(0, str(run.ROOT.parent))
from verification.review import check


GODOT = "Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org"
BERTHING = {
    "model": {"states": 90, "transitions": 1660, "rejected": 1059},
    "production": {
        "godot": GODOT, "trials": 4, "commands": 108, "live_states": 9,
        "unchanged_rejections": 40, "exact_restores": 16,
        "first_rejection": {
            "step": 3, "command": ["pair", 1, 6], "reason": "local diagnostic /private",
            "endpoints": [[2, 2, 6, "locked"], [6, 1, 2, "locked"], [0, 0, 0, "manual"]],
        },
    },
}
ASYMMETRIC = {"failure": "nonreciprocal endpoints",
              "trace": [["pair", 1, 6], ["contact", 0, 0], ["release", 1, 0]]}
EDITOR = GODOT + "\nPASS depth 5, 648 histories, 1511 edges (478 rejected), 76 additional journey steps\n"
REDO = "root child undo bad_socket.can_redo expected True, observed False\n"


def process(code, out="", err=""):
    return subprocess.CompletedProcess([], code, json.dumps(out) if isinstance(out, dict) else out, err)


class ReplayTests(unittest.TestCase):
    def replay(self, name, *outputs):
        execute = Mock(side_effect=outputs)
        evidence = replays.replay(name, execute)
        self.assertEqual(execute.call_args_list, [call(*command) for command in replays.COMMANDS[name]])
        self.assertNotIn("/private", json.dumps(evidence))
        return evidence

    def reject(self, name, *outputs):
        with self.assertRaises((ValueError, subprocess.CalledProcessError)):
            self.replay(name, *outputs)

    def test_berthing_replays_the_real_model_mutant(self):
        fault = run.execute("berthing/check.py", "--mutant")
        self.assertEqual(json.loads(fault.stdout), ASYMMETRIC)
        report = self.replay("berthing", process(0, BERTHING), fault)
        self.assertEqual(report["production"]["exact_restores"], 16)
        self.assertEqual(report["control"], ASYMMETRIC)

    def test_berthing_requires_the_full_typed_observation(self):
        normal = json.dumps(BERTHING)
        for bad in (normal.replace("1660", "1659"), normal.replace("108", "0"),
                    normal.replace("6, 1, 2", "6, true, 2"), normal.replace(GODOT, "/private"),
                    normal.replace('"step": 3', '"step": 0, "step": 3'),
                    normal.replace('"step": 3', '"step": 3, "log": "/private"'),
                    normal.replace("16,", "1e999,"), "{}", "[]"):
            self.reject("berthing", process(0, bad), process(1, ASYMMETRIC))
        self.reject("berthing", process(1, BERTHING), process(1, ASYMMETRIC))

    def test_an_unrelated_berthing_failure_cannot_satisfy_the_control(self):
        for fault in (process(0, ASYMMETRIC), process(2, ASYMMETRIC), process(1),
                      process(1, ASYMMETRIC, "unrelated error"),
                      process(1, dict(ASYMMETRIC, trace=ASYMMETRIC["trace"][:-1])),
                      process(1, dict(ASYMMETRIC, failure="lossy rejection"))):
            self.reject("berthing", process(0, BERTHING), fault)

    def test_editor_checks_depth_counts_and_exact_failure(self):
        correct = process(1, err=REDO)
        report = self.replay("editor_history", process(0, EDITOR), correct)
        self.assertEqual(report["edges"], 1511)
        for short in (EDITOR.replace("5,", "4,"), EDITOR.replace("1511", "354"),
                      EDITOR.replace(GODOT, "/private"), EDITOR + "another line\n"):
            self.reject("editor_history", process(0, short), correct)
        for bad in (process(1, err="Set GODOT to a trusted editor executable"), process(1),
                    process(1, err="unrelated error\n" + REDO), process(1, EDITOR, REDO),
                    process(1, err=REDO.replace("can_redo", "can_undo")), process(0, err=REDO)):
            self.reject("editor_history", process(0, EDITOR), bad)

    def test_review_uses_registered_queries_and_keeps_process_details_private(self):
        self.assertIs(check.OBLIGATIONS, check.solver.MODELS["review/intake.smt2"])
        output = io.StringIO()
        failure = subprocess.CalledProcessError(1, ["/private/z3"])
        with patch.object(check.solver, "solve", side_effect=failure), redirect_stdout(output):
            self.assertEqual(check.main(["--prove", "--json"]), 2)
        self.assertEqual(json.loads(output.getvalue())["status"], "failed")
        self.assertNotIn("/private", output.getvalue())

    def test_real_review_pair_and_wrong_or_missing_witnesses(self):
        clean, fault = [run.execute(*cmd) for cmd in replays.COMMANDS["review"]]
        self.assertEqual((clean.returncode, fault.returncode), (0, 1))
        report = self.replay("review", clean, fault)
        self.assertEqual(report["exploration"]["transitions"], 32750)
        self.assertTrue(report["attempt_control"]["observed"]["complete"])
        self.assertNotIn("solver_requested", report)
        self.reject("review", clean, clean)
        self.reject("review", clean, process(1, clean.stdout))
        self.reject("review", clean, process(1, err="Traceback /private"))
        for index in (0, 1):
            row = json.loads((clean, fault)[index].stdout)
            for path, key, value in ((("exploration",), "late_failures", 0),
                                     (("attempt_control",), "trace", []),
                                     (("attempt_control", "expected"), "stale", True),
                                     (("attempt_control", "observed"), "complete", 1),
                                     ((), "solver_requested", True), ((), "log", "/private")):
                damaged = deepcopy(row)
                item = damaged
                for part in path:
                    item = item[part]
                item[key] = value
                pair = [clean, fault]
                pair[index] = process(index, damaged)
                self.reject("review", *pair)


if __name__ == "__main__":
    unittest.main()
