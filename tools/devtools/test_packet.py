"""Offline examples for a single task. Never claim or post."""
from contextlib import redirect_stderr, redirect_stdout
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import board
from devtools import packet


class PacketTests(unittest.TestCase):
    def invoke(self, *args, error=False):
        with redirect_stdout(io.StringIO()) as out, redirect_stderr(io.StringIO()) as err:
            code = packet.main(list(args))
        self.assertNotIn("private-value", out.getvalue() + err.getvalue())
        if error:
            self.assertNotEqual(code, 0)
            self.assertEqual(out.getvalue(), "")
            self.assertTrue(err.getvalue())
        else:
            self.assertEqual(code, 0, err.getvalue())
        return out.getvalue()

    def test_real_issue_and_public_drafts(self):
        result = json.loads(self.invoke("M50-01", "--json"))
        self.assertEqual(result["issue"], board.ISSUES + "34")
        self.assertEqual(result["hub"], board.HUB)
        self.assertEqual(result["goal"], "SIM-01")
        self.assertIn("ignition", result["accept"])
        self.assertIn("tests/rigid/clock_partitions.gd", result["paths"])
        self.assertFalse(result["claim_created"])
        self.assertFalse(result["board_checked"])
        self.assertIn("python3 tools/verify.py --phase-timeout 0", result["commands"]["verify"])
        self.assertIn("python3 tools/dev.py self-test", result["commands"]["verify"])
        for event in ("claim", "review", "handoff"):
            self.assertIn(f"python3 tools/board.py --task M50-01 --event {event}",
                          result["commands"][event + "_draft"])
        if result["base"]:
            self.assertRegex(result["base"], r"^[0-9a-f]{40}(?:[0-9a-f]{24})?$")
            self.assertIn("--base " + result["base"], result["commands"]["claim_draft"])
        self.assertIn("No claim", self.invoke("M50-01"))

    def test_archive_has_no_parent_revision_or_private_data(self):
        with tempfile.TemporaryDirectory() as home:
            root = Path(home)
            for name in ("tasks", "docs", "contexts"):
                (root / name).mkdir()
            (root / "docs/flight.md").write_text("## SIM-01")
            def task(key, path, needs, **fields):
                return dict(id=key, goal="SIM-01", accept="Measure thrust", paths=[path], needs=needs, **fields)
            entries = [
                task("A", "core", []),
                task("B", "core", ["A"], status="done", note="private-value",
                     evidence=dict(command="private-value", revision="123", result="private-value")),
                task("C", "core/flight", ["B"], claim={"path": "private-value"}),
                task("D", "core/flight/control.gd", ["C"]),
                task("E", "core/flightline", ["B"]),
            ]
            (root / "tasks/work.json").write_text(json.dumps(entries))
            (root / "contexts/flight.json").write_text(json.dumps(dict(
                name="Flight", terms={}, owns="thrust", scopes={"domain": ["core/flight"]},
                api={"core/flight/control.gd": "Read thrust"}, consumes={}, suites=[])))
            with patch.object(packet, "ROOT", root), patch.object(packet.subprocess, "check_output") as git:
                result = json.loads(self.invoke("C", "--json"))
                git.assert_not_called()
            self.assertIsNone(result["base"])
            self.assertNotIn("private_claims", result["commands"])
            self.assertEqual(result["issue"], board.HUB)
            self.assertEqual(result["needs"], ["B"])
            self.assertEqual(result["missing_evidence"], ["A"])
            self.assertEqual(set(result["overlaps"]), {"A", "D"})
            self.assertIn("core/flight/control.gd", result["contracts"])
            self.assertNotIn("--base", result["commands"]["claim_draft"])
            self.assertIn("--path core/flight", result["commands"]["review"])

    def test_claim_lookup_is_a_private_suggestion_even_for_completed_work(self):
        with patch.object(packet, "base_commit", return_value="a" * 40):
            packet_data = json.loads(self.invoke("M50-01", "--json"))
            text = self.invoke("M50-01")
        lookup = "python3 tools/tasks.py show M50-01"
        self.assertEqual(packet_data["commands"]["private_claims"], lookup)
        self.assertIn(lookup, text)
        self.assertIn("claim and conflicts", text)
        self.assertIn("private", text)
        self.assertLess(text.index(lookup), text.index("--event claim"))

    def test_bad_ids_and_unsafe_revisions_never_reach_output(self):
        for key in ("private-value", "--private-value", "M50-01;private-value", "../private-value"):
            self.invoke(key, error=True)
        with patch.object(packet.subprocess, "check_output", return_value=b"private-value\n"):
            self.assertIsNone(json.loads(self.invoke("M50-01", "--json"))["base"])


if __name__ == "__main__":
    unittest.main()
