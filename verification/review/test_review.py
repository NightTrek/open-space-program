"""Replay the intake comparison and verification controls without Git or Godot."""
from contextlib import redirect_stdout
from dataclasses import replace
import io
from itertools import permutations, product
import json
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.review_evidence.state import Intake, MODES, Receipt, decide
from verification import solver
from verification.review import check


class BundleTest(unittest.TestCase):
    def setUp(self):
        self.key = Intake("a" * 40, "b" * 40, "c" * 40, "retry")
        self.green = tuple(Receipt(self.key, mode, True) for mode in MODES)

    def test_retry_cannot_use_an_old_self_test(self):
        old = replace(self.key, attempt="first")
        mixed = self.green[:2] + (Receipt(old, "production-self-test", True),)
        for order in permutations(mixed):
            decision = decide(self.key, iter(order))
            self.assertFalse(decision.complete)
            self.assertEqual(decision.stale, 1)
            self.assertEqual(decision.missing, ("production-self-test",))
            self.assertEqual(decision.failed, ())

    def test_complete_replacement_and_extra_old_result(self):
        self.assertEqual(MODES, ("headless", "rendered", "production-self-test"))
        for key in (self.key, Intake("1" * 64, "2" * 64, "3" * 64, "run 7")):
            green = tuple(Receipt(key, mode, True) for mode in MODES)
            for order in permutations(green):
                self.assertTrue(decide(key, order).complete)
            for field in ("base", "head", "tree", "attempt"):
                newer = replace(key, **{field: "e" * len(key.base)})
                old = decide(newer, green)
                self.assertEqual((old.stale, old.missing), (3, MODES))
                self.assertFalse(old.complete)
                extra = decide(key, green + (Receipt(newer, "rendered", False),))
                self.assertFalse(extra.complete)
                self.assertEqual((extra.stale, extra.failed, extra.missing), (1, (), ()))

    def test_missing_failed_duplicate_and_late_failure(self):
        self.assertEqual(decide(self.key, ()).missing, MODES)
        for i, mode in enumerate(MODES):
            others = self.green[:i] + self.green[i + 1:]
            missing = decide(self.key, others)
            self.assertEqual(missing.missing, (mode,))
            self.assertFalse(missing.complete)
            red = Receipt(self.key, mode, False)
            failed = decide(self.key, (*others, red))
            self.assertFalse(failed.complete)
            self.assertEqual((failed.failed, failed.missing), ((mode,), ()))
            duplicate = decide(self.key, (*self.green, self.green[i]))
            self.assertFalse(duplicate.complete)
            self.assertEqual(duplicate.duplicates, (mode,))
            for order in permutations((*self.green, red)):
                late = decide(self.key, order)
                self.assertFalse(late.complete)
                self.assertEqual((late.failed, late.duplicates), ((mode,), (mode,)))

    def test_bad_key_is_never_an_authority(self):
        for field, value in (("base", None), ("base", "a" * 39), ("head", "C" * 40),
                             ("tree", "0" * 40), ("tree", "a" * 64), ("head", "d" * 40 + "\n"),
                             ("attempt", ""), ("attempt", "   "), ("attempt", 1)):
            with self.subTest(field=field, value=value):
                invalid = replace(self.key, **{field: value})
                with self.assertRaises(ValueError):
                    decide(invalid, [Receipt(invalid, mode, True) for mode in MODES])
                bad = decide(self.key, [*self.green, Receipt(invalid, "headless", True)])
                self.assertFalse(bad.complete)
                self.assertEqual((bad.stale, bad.malformed), (0, 1))

    def test_invalid_is_distinct_from_stale(self):
        old = replace(self.key, attempt="first")
        bad = (None, {}, Receipt(self.key, "unknown", True), Receipt(old, [], True),
               Receipt(None, "headless", True), Receipt(self.key, "rendered", 1),
               Receipt(old, "rendered", "false"))
        for row in bad:
            decision = decide(self.key, (*self.green, row))
            self.assertFalse(decision.complete)
            self.assertEqual((decision.stale, decision.malformed), (0, 1))
        combined = decide(self.key, (*bad, Receipt(old, "headless", True), *self.green))
        self.assertEqual((combined.stale, combined.malformed, combined.missing), (1, len(bad), ()))


class CheckerTest(unittest.TestCase):
    def run_check(self, *args):
        return subprocess.run([sys.executable, "-B", check.__file__, *args],
                              text=True, capture_output=True)

    def test_complete_domain_and_control(self):
        result = self.run_check("--json")
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["status"], "passed")
        self.assertFalse(report["solver_requested"])
        self.assertEqual(report["exploration"], dict(states=1750, transitions=32750,
                         replacements=2500, complete_states=4, invalidations=70, late_failures=12))
        self.assertEqual(report["attempt_control"]["expected"]["stale"], 1)

    def test_exact_mutant_failure(self):
        result = self.run_check("--mutant", "--json")
        self.assertEqual(result.returncode, 1, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["status"], "failed")
        witness = report["attempt_control"]
        self.assertEqual(witness["trace"], [
            "replace original with retry and keep bundle", "retry headless pass",
            "retry rendered pass", "original production-self-test pass"])
        self.assertEqual(witness["expected"], dict(complete=False, stale=1, malformed=0,
                         missing=["production-self-test"], duplicates=[], failed=[]))
        self.assertEqual(witness["observed"], dict(complete=True, stale=0, malformed=0,
                         missing=[], duplicates=[], failed=[]))

    def test_solver_output_is_checked_in_full(self):
        valid = "\n".join(item for row in check.OBLIGATIONS for item in row)
        with patch.object(solver, "solve", return_value=("Z3 example", valid)):
            self.assertEqual(check.prove()["solver"], "Z3 example")
        for result in (("", valid), ("Z3", ""), ("Z3", valid + "\nsat"),
                       ("Z3", valid.replace("unsat", "unknown", 1)),
                       ("Z3", valid.replace("unsat", "sat", 1)),
                       ("Z3", valid.replace("sat\nunsat", "unsat\nsat", 1))):
            with patch.object(solver, "solve", return_value=result):
                with self.assertRaises(ValueError):
                    check.prove()

    def test_missing_solver_cannot_look_like_a_mutant(self):
        stream = io.StringIO()
        with patch.object(solver, "solve", side_effect=ValueError("No Z3")), redirect_stdout(stream):
            self.assertEqual(check.main(["--prove", "--mutant", "--json"]), 2)
        report = json.loads(stream.getvalue())
        self.assertEqual(report["status"], "failed")
        self.assertTrue(report["solver_requested"])
        self.assertNotIn("attempt_control", report)

    def test_mismatch_in_the_real_kernel_cannot_count_as_control(self):
        def incorrect(expected, receipts):
            # If the production decision already ignores attempts, the mutation
            # itself cannot establish that the checker can detect a regression.
            rows = [replace(r, intake=replace(r.intake, attempt=expected.attempt)) for r in receipts]
            return decide(expected, rows)

        stream = io.StringIO()
        with patch.object(check.state, "decide", incorrect), redirect_stdout(stream):
            self.assertEqual(check.main(["--mutant", "--json"]), 2)
        failure = json.loads(stream.getvalue())["difference"]
        self.assertEqual(failure["trace"], [
            "replace original with retry and keep bundle", "original headless pass"])
        self.assertEqual(failure["expected"]["stale"], 1)
        self.assertEqual(failure["observed"]["stale"], 0)

    def test_matching_attempt_cannot_hide_a_different_tree(self):
        def ignore_tree(expected, receipts):
            rows = [replace(r, intake=replace(r.intake, tree=expected.tree)) for r in receipts]
            return decide(expected, rows)

        output = io.StringIO()
        with patch.object(check.state, "decide", ignore_tree), redirect_stdout(output):
            self.assertEqual(check.main(["--mutant", "--json"]), 2)
        failure = json.loads(output.getvalue())["difference"]
        self.assertIn("tree", failure["trace"][0])
        self.assertEqual(failure["expected"]["missing"], ["headless"])
        self.assertTrue(failure["observed"]["complete"])

    def test_isolate_each_field_mode_and_git_id_width(self):
        seen = []

        def capture(key, rows):
            different, = [r for r in rows if r.intake != key]
            field, = [k for k in vars(key) if getattr(key, k) != getattr(different.intake, k)]
            self.assertEqual([r.mode for r in rows if r.ok], list(MODES))
            seen.append((len(key.tree), field, different.mode))
            return decide(key, rows)

        with patch.object(check.state, "decide", capture):
            self.assertEqual(check.check_identities(), 24)
        self.assertCountEqual(seen, product((40, 64), ("base", "head", "tree", "attempt"), MODES))

    def test_boolean_counts_are_diagnostic_mismatches(self):
        old = check.model.Observation(0, "headless", True)
        for field, event in (("stale", old), ("malformed", None)):
            def wrong_type(expected, receipts, field=field):
                return replace(decide(expected, receipts), **{field: True})

            expected = check.model.oracle(1, (event,))
            with self.subTest(field=field), patch.object(check.state, "decide", wrong_type):
                with self.assertRaises(check.Difference):
                    check.compare(1, (event,), expected, ("one bad receipt",))

    def test_boolean_zero_cannot_complete_the_expected_control(self):
        def wrong_type(expected, receipts):
            return replace(decide(expected, receipts), malformed=False)

        with patch.object(check.state, "decide", wrong_type), self.assertRaises(check.Difference):
            check.control()


if __name__ == "__main__":
    unittest.main()
