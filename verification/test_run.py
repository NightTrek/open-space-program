"""Independent checks for the optional cross-domain evidence runner."""
import json
import subprocess
from unittest.mock import patch
import unittest

import run
import solver


class EvidenceTests(unittest.TestCase):
    def test_feasible_assumptions_and_no_counterexample(self):
        required = (("law", "sat", "unsat"), ("witness", "sat"))
        clean = "law\nsat\nunsat\nwitness\nsat\n"
        self.assertEqual(solver.check(clean, required), {"law": ["sat", "unsat"], "witness": ["sat"]})
        for broken in (clean.replace("law", "other"), clean.replace("unsat", "unknown"),
                       clean.replace("sat", "unsat", 1), clean.replace("unsat", "sat"),
                       clean[:-5], clean + "sat\n", clean + "(error bad)\n", ""):
            with self.assertRaises(ValueError):
                solver.check(broken, required)

    def test_negative_control_requires_the_expected_measurement(self):
        witness = "FAIL tie.used_kg: expected 0.78125 kg, observed 0.46875 kg, error 0.3125 kg > 7.11e-15 kg"
        def result(code, detail):
            return subprocess.CompletedProcess([], code, stdout="", stderr=detail + "\n")

        run.confirm_mutation(result(1, witness))
        for code, text in [(0, witness), (1, "other"), (-1, witness), (1, witness.replace("0.3125", "0.3124")),
                           (1, "unrelated error\n" + witness), (1, witness.replace("tie.", "another."))]:
            with self.assertRaises(ValueError):
                run.confirm_mutation(result(code, text))

    def test_each_query_has_a_named_expectation(self):
        import re
        for model, claims in solver.MODELS.items():
            raw = (solver.ROOT / model).read_text(encoding="utf-8")
            self.assertEqual(re.findall(r'^\(echo "([^"]+)"\)', raw, re.MULTILINE), [r[0] for r in claims])
            self.assertEqual(raw.count("(check-sat)"), sum(len(r) - 1 for r in claims))

    def test_json_is_neither_a_proof_nor_automatically_valid_evidence(self):
        for report in ['{}', '[]', '{"status":"failed"}', '{"ok":false}', '{"count":null}',
                       '{"count":2,"count":3}', '{"count":NaN}', '{"count":1e9999}']:
            result = subprocess.CompletedProcess([], 0, stdout=report, stderr="")
            with self.subTest(report=report), patch.object(run, "execute", return_value=result):
                with self.assertRaises(ValueError):
                    run.measurements("example")

    def test_every_registered_proof_and_witness_is_checked(self):
        valid = {name: {"solver": "local", "answers": {q: list(values) for q, *values in clauses}}
                 for name, clauses in solver.MODELS.items()}
        first = next(iter(valid))
        query = next(iter(valid[first]["answers"]))
        def test_program(report):
            result = subprocess.CompletedProcess([], 0, stdout=json.dumps(report), stderr="")
            with patch.object(run, "execute", return_value=result):
                return run.proofs()
        self.assertEqual(test_program(valid), valid)
        for broken in ({n: v for n, v in valid.items() if n != first},
                       dict(valid, other={"solver": "unused"}),
                       {**valid, first: {"solver": "local", "answers": {}}},
                       {**valid, first: {"solver": "", "answers": valid[first]["answers"]}},
                       {**valid, first: {"solver": "local", "answers": {
                           **valid[first]["answers"], query: ["unknown"]}}}):
            with self.assertRaises(ValueError):
                test_program(broken)

    def test_partial_experiment_cannot_pass_as_a_complete_run(self):
        for script, report in [("staging/check.py", {"bounded": {"trees": 1}}),
                               ("propellant/check.py", {"godot": "engine"}),
                               ("claims/check.py", {"scope_matrix": {}}),
                               ("coast/check.py", {"godot": "engine"})]:
            result = subprocess.CompletedProcess([], 0, stdout=json.dumps(report), stderr="")
            with self.subTest(script=script), patch.object(run, "execute", return_value=result):
                with self.assertRaises(ValueError):
                    run.measurements(script)

    def test_unavailable_evidence_cannot_be_a_pass(self):
        good = lambda: {"measurements": 1}

        def broken():
            raise ValueError("private error")

        summary = run.assess({"first": good, "second": broken, "third": good})
        self.assertEqual(summary["status"], "failed")
        self.assertIn("third", summary["checks"])
        self.assertEqual(summary["checks"]["second"]["status"], "failed")
        self.assertNotIn("private error", str(summary))
        self.assertEqual(run.assess({"ok": good})["status"], "passed")


if __name__ == "__main__":
    unittest.main()
