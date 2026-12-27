"""Cross-clone planning with untrusted public pull request metadata."""
import io
import json
import unittest

from pulls import announce, notice_lines, read_pulls, report
from work.graph import validate


class PublicBoardTests(unittest.TestCase):
    def setUp(self):
        self.items = [
            dict(id="NAV-1", goal="NAV", needs=[], paths=["navigation/"], accept="fly"),
            dict(id="NAV-2", goal="NAV", needs=["NAV-1"], paths=["navigation/map.gd"], accept="orbit"),
            dict(id="SHIP-1", goal="NAV", needs=[], paths=["ships/a"], accept="build"),
        ]
        self.prior = validate(self.items, "NAV")
        self.tasks = {item["id"]: item for item in self.items}

    def from_rows(self, rows, **options):
        text = "\n".join(json.dumps(row) for row in rows)
        return report(self.tasks, self.prior, read_pulls(io.StringIO(text)), **options)

    def test_multiple_people_and_ancestor_scope(self):
        rows = [dict(number=1, branch="work/NAV-1"), dict(number=4, body="Open-Orbit-Task NAV-2"),
                dict(number=9, branch="work/NAV-1", draft=True)]
        result = self.from_rows(rows)
        self.assertEqual(result["ready_without_notice"], ["SHIP-1"])
        self.assertEqual(result["announced"]["NAV-1"], [1, 9])
        self.assertEqual(result["overlap"]["NAV-1"], [1, 4, 9])
        self.assertEqual(result["overlap"]["NAV-2"], [1, 4, 9])

    def test_format_compatibility_and_duplicates_across_pages(self):
        row = dict(number=9, head=dict(ref="work/NAV-1"), body="Open-Orbit-Task NAV-1 SHIP-1")
        result = self.from_rows([[row], [[row]]])
        self.assertEqual(result["announced"], {"NAV-1": [9], "SHIP-1": [9]})
        self.assertEqual(result["open_pulls"], 1)
        self.assertEqual(result["overlap"], {})

    def test_never_echo_metadata_or_execute_pr_text(self):
        text = "Open-Orbit-Task NAV-2\nsecret-label\nOpen-Orbit-Task unknown"
        rows = [dict(number=33, body=text, user="secret-label", paths=["ships/a"]),
                dict(number=17, state="closed", branch="work/SHIP-1"),
                dict(number=12, title="Open-Orbit-Task SHIP-1", body=None)]
        result = self.from_rows(rows)
        self.assertNotIn("secret-label", json.dumps(result))
        self.assertEqual(result["unrecognized"], [33])
        self.assertEqual(result["ready_without_notice"], ["SHIP-1"])
        self.assertEqual(result["no_task"], [12])
        self.assertEqual(self.from_rows(rows, task="NAV-1")["related"], [33])
        self.assertEqual(self.from_rows(rows, task="SHIP-1")["related"], [])

    def test_documented_marker(self):
        self.assertEqual(announce(dict(branch="work/NAV-1", body="Other\nOpen-Orbit-Task NAV-1 SHIP-1\r\n")),
                         {"NAV-1", "SHIP-1"})

    def test_published_colon_markers_and_plain_lines_can_coexist(self):
        # The flight solver and gravity reports use a colon. Old PR templates omit it.
        checks = {27: ("M27-01", "M27-02", "M27-03", "M27-04", "M28-01", "M28-02", "M28-03"),
                  28: ("M29-01", "M30-01", "M31-01")}
        for number, tasks in checks.items():
            body = "\r\n".join("Open-Orbit-Task: " + task for task in tasks)
            self.assertEqual(announce(dict(number=number, body=body)), set(tasks))
        rows = [dict(number=5, body="Open-Orbit-Task NAV-1\nOpen-Orbit-Task: NAV-2 SHIP-1"),
                dict(number=6, body="Open-Orbit-Task:\tNAV-2")]
        self.assertEqual(self.from_rows(rows)["announced"], {"NAV-1": [5], "NAV-2": [5, 6], "SHIP-1": [5]})

    def test_documentation_and_issue_text_do_not_create_notices(self):
        example = ("````text\nOpen-Orbit-Task NAV-2\n```\n"
                   "Open-Orbit-Task: NAV-1\n````\n"
                   "  ~~~txt\nOpen-Orbit-Task NAV-2\n~~~\n"
                   "> Open-Orbit-Task NAV-1\n    Open-Orbit-Task NAV-2\n"
                   "<!--\nOpen-Orbit-Task NAV-2\n-->\nOpen-Orbit-Task SHIP-1")
        self.assertEqual(announce(dict(body=example)), {"SHIP-1"})
        data = self.from_rows([dict(number=7, body="Open-Orbit-Task: NAV-1 private-label"),
                               dict(number=8, body=example, title="Open-Orbit-Task NAV-1")])
        self.assertNotIn("private-label", json.dumps(data))
        self.assertEqual(data["unrecognized"], [7])
        self.assertEqual(data["announced"], {"NAV-1": [7], "SHIP-1": [8]})

    def test_hidden_markers_do_not_announce_work(self):
        hidden = ("Review notes <!-- private-example\nOpen-Orbit-Task NAV-2\n"
                  "Open-Orbit-Task: SHIP-1 private-label\n-->")
        result = self.from_rows([dict(number=9, branch="topic", body=hidden)])
        self.assertEqual(result["no_task"], [9])
        self.assertEqual(result["announced"], {})
        self.assertEqual(result["unrecognized"], [])
        self.assertNotIn("private-", json.dumps(result))

    def test_multiple_comments_preserve_original_column_zero(self):
        body = ("Open-Orbit-Task NAV-1\r\n  Notes <!-- one --> more <!-- two\r\n"
                "Open-Orbit-Task: NAV-2\r\n--> <!-- three\r\n"
                "```\r\nOpen-Orbit-Task NAV-2\r\n-->Open-Orbit-Task NAV-2\r\n"
                "<!-- four -->Open-Orbit-Task NAV-2\r\nOpen-Orbit-<!-- -->Task NAV-2\r\n"
                "Open-Orbit-Task<!-- --> NAV-2\r\nOpen-Orbit-Task: SHIP-1")
        self.assertEqual(announce(dict(body=body)), {"NAV-1", "SHIP-1"})

    def test_literal_openers_cannot_hide_following_markers(self):
        for example in ("Use `<!--` to start", "Use ``a ` <!--`` here", r"Escaped \<!--",
                        r"Use \``<!--`", r"Use `<!--\`", r"Use `C:\`` <!-- here`",
                        "    Example <!--", "\tExample <!--", "> Quote <!--",
                        "````text\n<!--\n````", "  ~~~\nExample <!--\n~~~"):
            with self.subTest(example=example):
                body = example + "\nOpen-Orbit-Task NAV-1"
                self.assertEqual(announce(dict(body=body)), {"NAV-1"})

    def test_only_visible_notices_survive_code_and_comment_boundaries(self):
        claim = "Open-Orbit-Task NAV-1\nOpen-Orbit-Update claim"
        sample = "Open-Orbit-Task SHIP-1\nOpen-Orbit-Update release"
        for example in ("    <!--\n", f"   <!--\n{sample}\n    -->\n",
                        f"Notes\n    <!--\n{sample}\n-->\n", "Notes\n\n    <!--\n",
                        f"Notes\n    Explain <!-- example\n{sample}\n-->\n",
                        f"Notes\n\tExplain <!-- example\n{sample}\n-->\n",
                        "Notes\n\n    Explain <!-- example\n",
                        f"~~~\n    ~~~\n{sample}\n~~~", "~~~\n   ~~~",
                        f"Use `C:\\` here. <!-- sample `draft`\n{sample}\n-->\n",
                        f"Use ``C:\\`` here. <!-- sample ``draft``\n{sample}\n-->\n",
                        f"Escaped \\`<!-- sample `draft`\n{sample}\n-->\n"):
            with self.subTest(example=example):
                body = example + "\n" + claim
                markers = [line for line in notice_lines(body) if line.startswith("Open-Orbit-")]
                self.assertEqual(markers, claim.splitlines())

    def test_literal_and_real_openers_on_one_line(self):
        body = ("Use `<!--` here <!-- sample\nOpen-Orbit-Task NAV-2\n-->\n"
                "Open-Orbit-Task: NAV-1\nMore ` unmatched <!-- unfinished\nOpen-Orbit-Task SHIP-1")
        self.assertEqual(announce(dict(body=body)), {"NAV-1"})

    def test_visible_links_survive_literal_and_multiline_openers(self):
        body = "Use `<!--` here\nPR #87 <!-- #88\n#89 -->PR #90"
        visible = "\n".join(notice_lines(body))
        self.assertIn("PR #87", visible)
        self.assertIn("PR #90", visible)
        self.assertNotIn("#88", visible)
        self.assertNotIn("#89", visible)
        self.assertNotIn("<!--", visible)

    def test_comments_preserve_complete_task_tokens_only(self):
        body = ("Open-Orbit-Task NAV-1 <!-- NAV-2 --> SHIP-1\n"
                "Open-Orbit-Task NAV-2<!-- example -->0\nOpen-Orbit-Task NAV-<!-- -->2")
        result = self.from_rows([dict(number=1, body=body)])
        self.assertEqual(result["announced"], {"NAV-1": [1], "SHIP-1": [1]})

    def test_empty_and_malformed_input(self):
        self.assertEqual(self.from_rows([[]])["ready_without_notice"], ["NAV-1", "SHIP-1"])
        for row in [dict(number=True), dict(number=1, body={}), dict(number=1, branch=5)]:
            with self.assertRaises(ValueError):
                self.from_rows([row])
        with self.assertRaisesRegex(ValueError, "line 1"):
            list(read_pulls(io.StringIO("{")))


if __name__ == "__main__":
    unittest.main()
