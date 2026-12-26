"""Verify the synthetic handoff rehearsal without a checkout, game or network."""
from contextlib import redirect_stderr, redirect_stdout
import io
import json
from pathlib import Path
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from devtools import exercise
from work import claims, ledger


class ExerciseTests(unittest.TestCase):
    def invoke(self, *args, expected=0):
        with (redirect_stdout(io.StringIO()) as out, redirect_stderr(io.StringIO()) as err,
              patch.object(claims, "store_path", side_effect=AssertionError),
              patch("subprocess.Popen", side_effect=AssertionError)):
            self.assertEqual(exercise.main(list(args)), expected)
        text = out.getvalue() + err.getvalue()
        self.assertNotIn("private", text)
        self.assertNotIn("modules/", text)
        self.assertNotRegex(text, r"[a-f0-9]{32}")
        return text

    def test_partial_groups_and_control_without_pull_hints(self):
        for n, held, drafts, renamed, later, batch, following in (
                (1, 1, 0, 0, 0, 0, 0), (4, 1, 1, 1, 1, 1, 0),
                (7, 2, 2, 1, 1, 2, 1), (10, 2, 2, 2, 2, 4, 2)):
            with self.subTest(agents=n):
                result = json.loads(self.invoke("--agents", str(n), "--json"))
                self.assertEqual(result["status"], "passed")
                self.assertEqual(result["agents"], n)
                self.assertEqual(result["tasks"], n * 2)
                self.assertEqual(result["guarded_reissues"], n * 2)
                self.assertEqual(result["delayed_releases_refused"], n * 2)
                self.assertEqual(result["active_claims"], held)
                self.assertEqual(result["open_pulls"], drafts + renamed + later)
                self.assertEqual((result["drafts"], result["renames"], result["successor_changes"]),
                                 (drafts, renamed, later))
                self.assertEqual(result["control_batch"], n - held)
                self.assertEqual(result["ready"], n - held)
                self.assertEqual(result["batch"], batch)
                self.assertEqual(result["next_if_batch_recorded"], following)
                self.assertGreaterEqual(result["wall_s"], 0)
                self.assertIn("serial", result["assumptions"])

    def test_readable_summary_and_invalid_requests(self):
        text = self.invoke("--agents", "7")
        for phrase in ("Synthetic workers 7", "Delayed releases refused 14", "Starts 2",
                       "Conditional successors 1", "serial"):
            self.assertIn(phrase, text)
        for args in ([], ["--agents", "0"], ["--agents", "-2"], ["--agents", "private"]):
            with self.subTest(args=args), patch.object(ledger, "transaction", side_effect=AssertionError):
                self.invoke(*args, expected=2)

    def test_using_the_current_receipt_for_a_retry_is_detected(self):
        release = ledger.release

        def faulty(db, key, agent, *, generation=None):
            fresh = claims.read_rows(db)[key]["generation"]
            return release(db, key, agent, generation=fresh)

        with patch.object(ledger, "release", faulty):
            report = json.loads(self.invoke("--agents", "3", "--json", expected=1))
        self.assertEqual(report["status"], "failed")
        self.assertIn("delayed release", report["error"])

    def test_reused_first_generation_is_visible_even_when_the_last_is_fresh(self):
        ids = [SimpleNamespace(hex=token) for token in ("one", "one", "two")]
        with patch.object(ledger, "uuid4", side_effect=ids):
            report = json.loads(self.invoke("--agents", "1", "--json", expected=1))
        self.assertIn("reused", report["error"])

    def test_unexpected_database_diagnostics_are_private(self):
        with patch.object(ledger, "acquire", side_effect=ValueError("private")):
            self.assertEqual(json.loads(self.invoke("--agents", "1", "--json", expected=1))["status"], "failed")

    def test_missing_successor_change_detected_even_when_first_batch_agrees(self):
        requests = list(exercise.pulls(4))
        requests[-1] = json.dumps(dict(number=4, files=["unrelated.md"]))
        with patch.object(exercise, "pulls", return_value=requests):
            report = json.loads(self.invoke("--agents", "4", "--json", expected=1))
        self.assertIn("successor", report["error"])


if __name__ == "__main__":
    unittest.main()
