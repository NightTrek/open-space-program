"""Reject incomplete fleet measurements before the runner publishes a match."""
import json
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import run


class Results(unittest.TestCase):
    def setUp(self):
        self.options = SimpleNamespace(ticks=1, samples=2, sizes=[4])
        self.rows = [
            dict(flights=4, sample=i, tick=2, selected_ids=[1, 4], switches=1024,
                 before_bytes={"godot_static": 17000, "rss": None},
                 single_roster_bytes={"godot_static": 39000, "rss": None},
                 checkpoint_bytes=48398, final_sha256="a" * 64,
                 us=dict(setup=1, first=[1, 0], last=[0, 1], selection_batch=2,
                         snapshot=1, save=2, resume=3, resumed=[1]))
            for i in (1, 2)
        ]

    def parse(self):
        lines = ['ENGINE {"godot":"fixture","physical_bytes":-1}']
        lines.extend("SAMPLE " + json.dumps(row) for row in self.rows)
        lines.append("DONE 2")
        child = SimpleNamespace(returncode=0, stdout="\n".join(lines))
        with patch.object(run.subprocess, "run", return_value=child):
            return run.run(self.options)

    def test_zero_elapsed_and_unsupported_rss_are_valid(self):
        self.assertEqual(self.parse()[1], self.rows)

    def test_missing_sample(self):
        self.rows.pop()
        with self.assertRaisesRegex(SystemExit, "Incomplete fleet"):
            self.parse()

    def test_incomplete_continuation(self):
        self.rows[1]["us"]["resumed"].clear()
        with self.assertRaisesRegex(SystemExit, "Incomplete tick"):
            self.parse()

    def test_same_selection(self):
        self.rows[1]["selected_ids"] = [1, 1]
        with self.assertRaisesRegex(SystemExit, "Incomplete tick"):
            self.parse()

    def test_different_repeats(self):
        self.rows[1]["final_sha256"] = "b" * 64
        with self.assertRaisesRegex(SystemExit, "Final snapshot differs"):
            self.parse()

    def test_two_absent_digests_are_not_a_match(self):
        for row in self.rows:
            row["final_sha256"] = ""
        with self.assertRaisesRegex(SystemExit, "digest"):
            self.parse()

    def test_no_selection_batch(self):
        self.rows[1]["switches"] = 0
        with self.assertRaisesRegex(SystemExit, "measurement"):
            self.parse()

    def test_invalid_sample_values(self):
        for invalid in (-1, None, True, "10"):
            with self.subTest(value=invalid):
                self.rows[1]["us"]["last"][1] = invalid
                with self.assertRaisesRegex(SystemExit, "measurement"):
                    self.parse()

    def test_missing_checkpoint(self):
        self.rows[0]["checkpoint_bytes"] = 0
        with self.assertRaisesRegex(SystemExit, "measurement"):
            self.parse()

    def test_missing_or_corrupt_counters(self):
        self.rows[0]["before_bytes"]["rss"] = -1
        with self.assertRaisesRegex(SystemExit, "rss measurement"):
            self.parse()
        del self.rows[0]["before_bytes"]["rss"]
        with self.assertRaisesRegex(SystemExit, "rss measurement"):
            self.parse()

    def test_missing_resume_cost(self):
        del self.rows[0]["us"]["resume"]
        with self.assertRaisesRegex(SystemExit, "resume measurement"):
            self.parse()


if __name__ == "__main__":
    unittest.main()
