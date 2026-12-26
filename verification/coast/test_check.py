"""Check the coast failure control offline, including engine failures."""
from contextlib import redirect_stderr
import io
import json
import subprocess
import sys
import unittest
from unittest.mock import patch

import check


def reversed_turns():
    return {"turns": [
        {"p": check.bits([0, 0, -check.R]), "v": check.bits([0, check.V, 0])},
        {"p": check.bits([0, check.R, 0]), "v": check.bits([0, 0, check.V])},
    ]}


class Control(unittest.TestCase):
    def witness(self, data, status=0, log=""):
        def engine(command, *, cwd, **_):
            if data is not None:
                (cwd / "observations.json").write_text(data, encoding="utf-8")
            return subprocess.CompletedProcess(command, status, "Godot Engine vTEST\n" + log)

        stderr = io.StringIO()
        with (
            patch.object(check.subprocess, "run", engine), redirect_stderr(stderr),
            patch.object(sys, "argv", ["check.py", "--mutant", "--godot", sys.executable]),
        ):
            code = check.cli()
        return code, stderr.getvalue().strip()

    def test_exact_reversal(self):
        self.assertEqual(self.witness(json.dumps(reversed_turns())), (1, "FAIL " + check.SIGN_WITNESS))

    def test_incomplete_or_extra_damage(self):
        broken = reversed_turns()
        broken["turns"][1]["v"][0] = check.bits([float("nan")])[0]
        incorrectly_positioned = reversed_turns()
        incorrectly_positioned["turns"][0]["p"] = check.bits([0, 0, check.R])
        for data in (None, "{", "{}", '{"turns":["pv","pv"]}', json.dumps(broken), json.dumps(incorrectly_positioned)):
            with self.subTest(data=data):
                self.assertEqual(self.witness(data)[0], 2)

    def test_even_a_complete_witness_cannot_hide_a_crash(self):
        for status, log in ((1, ""), (-11, check.SIGN_WITNESS), (0, "SCRIPT ERROR: failure")):
            with self.subTest(status=status):
                self.assertEqual(self.witness(json.dumps(reversed_turns()), status, log)[0], 2)

    def test_missing_engine(self):
        with patch.object(check.shutil, "which", return_value=None):
            self.assertEqual(self.witness(None)[0], 2)


class Comparison(unittest.TestCase):
    def test_exact_radial_escape_and_optional_diagnostics(self):
        # (r/r0)^(3/2) = 1 + 3 v0 t/(2 r0) = 8 at 573440/120 s.
        # The exact radius quadruples and the speed halves.
        tick = 573440
        case = ("Parabola", (0, 2 * check.R, 0), (0, check.V, 0), [tick])
        target = {"p": check.bits([0, 8 * check.R, 0]), "v": check.bits([0, check.V / 2, 0])}
        sample = dict(tick=tick, energy=check.bits([0])[0], craft=target.copy(), map=target)
        raw = dict(kind="Parabola", samples=[sample])
        with check.localcontext() as context:
            context.prec = 56
            result = check.trace("radial", case, raw)
            self.assertLess(result["max_abs"]["craft"]["position_m"], 1e-12)
            sample["craft"]["v"] = check.bits([0, -check.V / 2, 0])
            with self.assertRaisesRegex(ValueError, "craft.velocity_mps"):
                check.trace("radial", case, raw)
            study = check.trace("radial", case, raw, edge=True)
            self.assertEqual(study["exceedances"], 1)
            self.assertEqual(study["first"]["error"], check.V)
            del sample["map"]["p"]
            with self.assertRaises(ValueError):
                check.trace("radial", case, raw, edge=True)


if __name__ == "__main__":
    unittest.main()
