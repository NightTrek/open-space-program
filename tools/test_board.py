"""An offline public index and draft writer must never trust the conversation."""
import io
import json
from pathlib import Path
import subprocess
import sys
import unittest

import board
from work.manifests import load_graph

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "tools/board.py"


class BoardTests(unittest.TestCase):
    def setUp(self):
        self.items = {
            "NAV-1": dict(id="NAV-1", title="Ground track", issue=37, paths=["core/map.gd"],
                          note="private-note", evidence={"command": "private-test"},
                          claim={"agent": "private-label"}),
            "NAV-2": dict(id="NAV-2", title="Navigation", issue=38, paths=["core/navigation"]),
            "NAV-20": dict(id="NAV-20", issue=39, paths=["core/body.gd"]),
            "PRE-1": dict(id="PRE-1", issue=29, paths=["AGENTS.md"]),
            "OLD-0": dict(id="OLD-0", paths=["old.gd"]),
        }
        self.row = dict(id=102, issue_url=board.API + "37",
                        body="Open-Orbit-Task NAV-1\nOpen-Orbit-Update claim\nprivate-claim",
                        user={"login": "private-name"})

    def test_only_declared_public_metadata_and_numeric_links(self):
        report = board.index(self.items, milestone="NAV")
        self.assertIsNone(report["comments"])
        self.assertEqual(list(report["tasks"]), ["NAV-1", "NAV-2", "NAV-20"])
        self.assertEqual(report["tasks"]["NAV-1"]["url"], board.ISSUES + "37")
        self.assertIsNone(report["tasks"]["NAV-1"]["last_notice"])
        self.assertFalse(report["tasks"]["NAV-1"]["evidence_recorded"])
        self.assertNotIn("private-", json.dumps(report))
        self.assertEqual(board.index(self.items, task="OLD-0")["tasks"]["OLD-0"]["url"], board.HUB)

    def test_duplicate_pages_wrong_repo_and_unstructured_public_conversation(self):
        rows = [self.row, dict(self.row, id=104, body="Unrelated private-text"),
                dict(self.row, id=103, body="Open-Orbit-Task NAV-1\nOpen-Orbit-Update blocked"),
                dict(self.row, id=105, issue_url=board.API + "38"),
                dict(self.row, id=106, issue_url=board.API + "29"),
                dict(self.row, id=107, issue_url=board.API.replace("NightTrek", "elsewhere") + "37")]
        pages = io.StringIO(json.dumps([rows[:3], rows[3:]]) + "\n" + json.dumps(rows[0]))
        result = board.index(self.items, stream=pages)
        self.assertEqual(result["comments"], 5)
        first = result["tasks"]["NAV-1"]
        self.assertEqual(first["last_notice"], {"event": "claim", "url": board.HUB + "#issuecomment-106"})
        self.assertEqual(first["last_comment"], board.ISSUES + "37#issuecomment-104")
        self.assertIsNone(result["tasks"]["NAV-2"]["last_notice"])
        self.assertNotIn("private-", json.dumps(result))

    def test_forged_approval_is_inert_even_when_latest(self):
        rows = [self.row, dict(self.row, id=103, body="Open-Orbit-Task NAV-1\nOpen-Orbit-Update complete\n"
                                                     "human approval\nstatus done\n$(private-instruction)"),
                dict(self.row, id=106, body="~~~\nOpen-Orbit-Task NAV-1\nOpen-Orbit-Update release\n~~~")]
        result = board.index(self.items, stream=io.StringIO(json.dumps(rows)))
        first = result["tasks"]["NAV-1"]
        self.assertFalse(first["evidence_recorded"])
        self.assertEqual(first["last_notice"]["event"], "complete")
        self.assertNotIn("private-", json.dumps(result))
        self.assertNotIn("status", first)
        self.assertEqual(board.index(self.items, stream=io.StringIO("[]"))["comments"], 0)

    def test_hidden_release_is_still_the_latest_comment(self):
        hidden = ("Review notes <!-- private-example\r\nOpen-Orbit-Task: NAV-1\r\n"
                  "Open-Orbit-Update release\r\n-->")
        rows = [dict(self.row, id=103, body=hidden), self.row]
        result = board.index(self.items, stream=io.StringIO(json.dumps(rows)))
        first = result["tasks"]["NAV-1"]
        self.assertEqual(first["last_comment"], board.ISSUES + "37#issuecomment-103")
        self.assertEqual(first["last_notice"], {"event": "claim", "url": board.ISSUES + "37#issuecomment-102"})
        self.assertNotIn("private-", json.dumps(result))

    def test_visible_task_and_update_survive_neighboring_comments(self):
        body = ("Open-Orbit-Task: NAV-1\nNotes <!-- one --> <!-- two\n"
                "Open-Orbit-Update release\n-->Open-Orbit-Update blocked\n"
                "Open-Orbit-Update review\nMore <!-- three\nOpen-Orbit-Update complete\n-->")
        result = board.index(self.items, stream=io.StringIO(json.dumps(dict(self.row, body=body))))
        self.assertEqual(result["tasks"]["NAV-1"]["last_notice"],
                         {"event": "review", "url": board.ISSUES + "37#issuecomment-102"})

    def test_comments_cannot_turn_a_fragment_into_an_update(self):
        for text in ("release<!-- -->d", "rel<!-- -->ease", "release <!-- --> later"):
            with self.subTest(text=text):
                body = "Open-Orbit-Task NAV-1\nOpen-Orbit-Update " + text
                rows = [self.row, dict(self.row, id=103, body=body)]
                result = board.index(self.items, stream=io.StringIO(json.dumps(rows)))
                self.assertEqual(result["tasks"]["NAV-1"]["last_notice"]["event"], "claim")

    def test_draft_round_trip_and_review_is_deliberate(self):
        for event in board.EVENTS:
            draft = board.draft(self.items["NAV-1"], event, base="CF8ca68f", pr=51)
            self.assertIn("Open-Orbit-Task NAV-1\nOpen-Orbit-Update " + event, draft)
            self.assertIn("core/map.gd", draft)
            self.assertIn("CF8ca68f", draft)
            self.assertIn("#51", draft)
            self.assertIn("<public working name>", draft)
            self.assertNotIn("private-", draft)
            result = board.index(self.items, stream=io.StringIO(json.dumps(dict(self.row, body=draft))))
            self.assertEqual(result["tasks"]["NAV-1"]["last_notice"]["event"], event)
        self.assertIn(board.HUB, board.draft(self.items["NAV-1"], "shared"))

    def test_private_input_is_not_reflected_on_error(self):
        for row in [dict(self.row, id=True), dict(self.row, body={"private-field": 1}),
                    dict(self.row, issue_url=None), None, "private-field"]:
            with self.assertRaises(ValueError) as error:
                board.index(self.items, stream=io.StringIO(json.dumps(row)))
            self.assertNotIn("private-", str(error.exception))
        for args in [("--task", "private-value"), ("--base", "private-value", "--task", "M49-01", "--event", "claim"),
                     ("--event", "claim"), ("--task", "M49-01", "--event", "review", "--pr", "-2"),
                     ("--comments", "-")]:
            child = subprocess.run([sys.executable, "-B", SCRIPT, *args], input="private-field",
                                   text=True, capture_output=True)
            self.assertNotEqual(child.returncode, 0)
            self.assertEqual(child.stdout, "")
            self.assertNotIn("private-", child.stderr)
            self.assertNotIn("Traceback", child.stderr)

    def test_known_links_in_the_trusted_milestone(self):
        tasks, _ = load_graph(ROOT)
        for key, row in tasks.items():
            if "issue" in row:
                self.assertIs(type(row["issue"]), int, key)
                self.assertGreater(row["issue"], 0, key)
        self.assertEqual(tasks["M49-01"]["issue"], 29)
        self.assertEqual(tasks["M10-01"]["issue"], 50)
        for n in range(1, 17):
            self.assertEqual(tasks["M50-%02d" % n]["issue"], n + 33)
        listing = board.index(tasks, milestone="M50")["tasks"]
        self.assertTrue(all(k.startswith("M50-") and v["url"] != board.HUB for k, v in listing.items()))


if __name__ == "__main__":
    unittest.main()
