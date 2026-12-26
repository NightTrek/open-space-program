"""Reconcile synthetic REST exports without network access or public writes."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import board
from board_reconcile import reconcile

SCRIPT = Path(__file__).with_name("board_reconcile.py").resolve()
TASK = "M50-01"
MARKER = "Open-Orbit-Task " + TASK
ISSUE = dict(number=34, state="open", labels=[{"name": "in progress"}])
DRAFT = dict(number=87, state="open", draft=True, body=MARKER)
TASKS = {TASK: dict(issue=34), "M50-02": dict(issue=35)}


def notice(number, event, user=1, *, issue=34, task=TASK, extra=""):
    return dict(id=number, issue_url=board.API + str(issue),
                user=dict(id=user, login=f"private-user-{user}"),
                body=f"Open-Orbit-Task {task}\nOpen-Orbit-Update {event}\n{extra}")


def reasons(result):
    return {entry["reason"] for entry in result["review"]}


class Reconciliation(unittest.TestCase):
    def test_paginated_exports_forward_and_reverse(self):
        samples = dict(comments=[notice(10, "claim"), notice(11, "handoff"), notice(12, "claim", 2)],
                       issues=[ISSUE, dict(ISSUE, number=35, state="closed")],
                       pulls=[DRAFT, dict(DRAFT, number=88, state="closed")])
        with tempfile.TemporaryDirectory() as home:
            outputs = []
            for reverse in (False, True):
                args = []
                for kind, rows in samples.items():
                    path = Path(home) / f"private-{kind}.json"
                    page = rows[::-1] if reverse else rows
                    path.write_text(json.dumps([[page[0]], page]) + "\n" + json.dumps(page[-1]))
                    args.extend(["--" + kind, path])
                run = subprocess.run([sys.executable, "-B", SCRIPT, *args], env={}, cwd=home,
                                     text=True, capture_output=True)
                self.assertEqual(run.returncode, 0, run.stderr)
                self.assertNotIn("private-", run.stdout)
                outputs.append(run.stdout)
            self.assertEqual(outputs[0], outputs[1])
            result = json.loads(outputs[0])
            self.assertEqual(result["counts"], dict(comments=3, issues=2, pulls=2))
            self.assertIn("handoff", reasons(result))
            self.assertIn("draft_missing_issue_link", reasons(result))
            self.assertIn("pull_link_unseen_on_board", reasons(result))
            self.assertNotIn("multiple_claimants", reasons(result))
            self.assertNotIn("88", outputs[0])

    def test_latest_claim_per_account_and_release_by_the_same_account(self):
        rows = [notice(10, "claim"), notice(11, "claim", 2), notice(12, "claim"),
                notice(13, "release", 3)]
        result = reconcile(TASKS, rows, [ISSUE], [])
        self.assertEqual(result, reconcile(TASKS, rows[::-1] * 2, [ISSUE], []))
        overlap, = [r for r in result["review"] if r["reason"] == "multiple_claimants"]
        self.assertEqual(overlap, dict(reason="multiple_claimants", task=TASK, issue=34,
                                       comments=[11, 12], count=2))
        self.assertIn("unmatched_release", reasons(result))
        rows.append(notice(14, "release", 2))
        self.assertNotIn("multiple_claimants", reasons(reconcile(TASKS, rows, [ISSUE], [])))

    def test_review_links_and_later_activity(self):
        review = dict(notice(12, "review", issue=29, extra="PR #87"),
                      created_at="2026-03-05T13:00:00+01:00")
        pull = dict(DRAFT, body=MARKER + "\nRefs " + board.ISSUES + "34",
                    updated_at="2026-03-05T12:01:00Z")
        rows = [notice(10, "claim"), review, notice(13, "progress")]
        result = reconcile(TASKS, rows, [ISSUE], [pull])
        self.assertIn("notice_after_review", reasons(result))
        self.assertIn("pull_updated_after_review", reasons(result))
        self.assertNotIn("draft_missing_issue_link", reasons(result))
        self.assertNotIn("pull_link_unseen_on_board", reasons(result))
        pull["updated_at"] = "2026-03-05T11:59:00Z"
        result = reconcile(TASKS, rows[:2], [ISSUE], [pull])
        self.assertNotIn("pull_updated_after_review", reasons(result))
        self.assertNotIn("notice_after_review", reasons(result))

    def test_labels_and_closed_work_are_advisory(self):
        rows = [notice(10, "claim"), notice(11, "handoff")]
        result = reconcile(TASKS, rows, [ISSUE], [dict(DRAFT, state="closed")])
        self.assertIn("in_progress_without_activity", reasons(result))
        result = reconcile(TASKS, rows[:1], [dict(ISSUE, labels=["help wanted"])], [])
        self.assertIn("help_wanted_with_activity", reasons(result))
        closed = dict(ISSUE, state="closed")
        result = reconcile(TASKS, [notice(3, "claim"), notice(4, "claim", 2)], [closed], [DRAFT])
        self.assertIn("open_pull_closed_issue", reasons(result))
        self.assertNotIn("multiple_claimants", reasons(result))

    def test_untrusted_notices_never_create_links_or_claims_for_another_task(self):
        rows = [notice(1, "claim", issue=35, extra="PR #87"),
                notice(2, "claim", 2, task="private-unknown"),
                dict(notice(3, "claim"), body="~~~\n" + notice(3, "claim")["body"] + "\n~~~"),
                dict(notice(4, "claim"), issue_url="https://private-host/issues/34"),
                notice(5, "claim", 5, extra="> PR #87\n<!-- #87 -->\n$(private-instruction)"),
                notice(6, "release", 5, extra="Open-Orbit-Update claim")]
        pull = dict(DRAFT, body=MARKER + " private-other\nOther/repo#34\n```\n#34\n```")
        result = reconcile(TASKS, rows, [dict(ISSUE, labels=["private-label"])], [pull])
        self.assertTrue({"unknown_task", "wrong_thread", "ambiguous_notice",
                         "draft_missing_issue_link", "pull_link_unseen_on_board"} <= reasons(result))
        self.assertNotIn("multiple_claimants", reasons(result))
        self.assertNotIn("private-", json.dumps(result))

    def test_conflicting_pages_and_absent_feeds_are_uncertain(self):
        rows = [notice(3, "release"), notice(3, "claim"), dict(notice(4, "claim"), user=None)]
        result = reconcile(TASKS, rows, [ISSUE])
        self.assertEqual(result, reconcile(TASKS, rows[::-1], [ISSUE]))
        self.assertTrue({"conflicting_comment", "missing_claimant", "missing_pulls_export"} <= reasons(result))
        self.assertNotIn("in_progress_without_activity", reasons(result))
        self.assertNotIn("multiple_claimants", reasons(result))
        result = reconcile(TASKS, pulls=[dict(DRAFT, body=None), dict(DRAFT, number=88, state=None)])
        self.assertTrue({"missing_comments_export", "missing_issues_export",
                         "draft_without_task", "unknown_pull_state"} <= reasons(result))
        self.assertNotIn("pull_link_unseen_on_board", reasons(result))

    def test_empty_exports_differ_from_unsupplied_and_conflicting_rows(self):
        empty = reconcile(TASKS, [], [ISSUE], [DRAFT])
        self.assertIn("pull_link_unseen_on_board", reasons(empty))
        self.assertNotIn("missing_comments_export", reasons(empty))
        conflict = [DRAFT, dict(DRAFT, draft=1)]
        result = reconcile(TASKS, [], [ISSUE], conflict)
        self.assertEqual(result, reconcile(TASKS, [], [ISSUE], conflict[::-1]))
        self.assertIn("conflicting_pull", reasons(result))
        self.assertNotIn("in_progress_without_activity", reasons(result))

    def test_issue_markers_cannot_redirect_the_index_and_links_are_task_specific(self):
        issues = [dict(ISSUE, body="Open-Orbit-Task M50-02 private-unknown"),
                  dict(ISSUE, number=35, labels=[]), dict(ISSUE, number=88, pull_request={})]
        pulls = [dict(DRAFT, body="Open-Orbit-Task: M50-01 M50-02\nRefs #34 #35")]
        rows = [notice(3, "review", extra="https://github.com/NightTrek/open-space-program/pull/87"),
                notice(4, "claim", issue=29, task="M50-01 M50-02")]
        result = reconcile(TASKS, rows, issues, pulls)
        self.assertEqual(result["counts"]["issues"], 2)
        self.assertTrue({"unknown_task", "wrong_thread", "review_time_unknown"} <= reasons(result))
        missing, = [r for r in result["review"] if r["reason"] == "pull_link_unseen_on_board"]
        self.assertEqual((missing["issue"], missing["task"]), (35, "M50-02"))
        self.assertNotIn("private-", json.dumps(result))

    def test_foreign_rows_cannot_close_a_task_or_claim_a_pull_link(self):
        issues = [dict(ISSUE, state="closed", url=board.API.replace("NightTrek", "private-repo") + "34")]
        pulls = [dict(DRAFT, html_url="https://github.com/private-repo/project/pull/87")]
        rows = [notice(3, "claim"), notice(5, "claim", 2)]
        result = reconcile(TASKS, rows, issues, pulls)
        self.assertIn("multiple_claimants", reasons(result))
        self.assertEqual(result["counts"], dict(comments=2, issues=0, pulls=0))
        self.assertNotIn("private-", json.dumps(result))

    def test_invalid_export_diagnostics_do_not_repeat_input_or_paths(self):
        for args, content in [(["--comments", "-"], "private-invalid"),
                              (["--issues", "-"], '{"number":34,"number":35,"private-test":5}'),
                              (["--issues", "/private-nonexistent/path"], "")]:
            run = subprocess.run([sys.executable, "-B", SCRIPT, *args], input=content,
                                 text=True, capture_output=True)
            self.assertNotEqual(run.returncode, 0)
            self.assertEqual(run.stdout, "")
            self.assertNotIn("private-", run.stderr)
            self.assertNotIn("Traceback", run.stderr)


if __name__ == "__main__":
    unittest.main()
