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

    def test_repeated_exports_combine_and_quarantine_conflicts_across_files(self):
        with tempfile.TemporaryDirectory() as home:
            def export(name, rows):
                path = Path(home) / f"private-{name}.json"
                path.write_text(json.dumps(rows))
                return path

            empty = export("empty", [])
            comments = export("claim", [notice(3, "claim")])
            issues = export("issues", [ISSUE])
            pulls = export("pulls", [DRAFT])
            for flag in ("--comments", "--co"):
                with self.subTest(flag=flag):
                    run = subprocess.run([sys.executable, "-B", SCRIPT, "--comments", comments,
                                          flag, empty, "--issues", issues, "--pulls", empty],
                                         text=True, capture_output=True, check=True)
                    result = json.loads(run.stdout)
                    self.assertEqual(result["counts"], dict(comments=1, issues=1, pulls=0))
                    self.assertNotIn("in_progress_without_activity", reasons(result))
            conflict = notice(3, "release")
            run = subprocess.run([sys.executable, "-B", SCRIPT, "--comments", comments, "--comments", "-",
                                  "--issues", issues, "--issues", empty, "--pulls", pulls, "--pulls", empty],
                                 input=json.dumps([conflict]), text=True, capture_output=True, check=True)
            result = json.loads(run.stdout)
            self.assertEqual(result["counts"], dict(comments=0, issues=1, pulls=1))
            self.assertIn("conflicting_comment", reasons(result))

    def test_invalid_export_usage_does_not_repeat_arguments(self):
        for args in (["--typo", "private-empty.json"], ["--private-flag"],
                     ["--comments", "-", "--comments", "-"]):
            with self.subTest(args=args):
                run = subprocess.run([sys.executable, "-B", SCRIPT, *args],
                                     input="[]", text=True, capture_output=True)
                self.assertEqual(run.returncode, 2)
                self.assertEqual(run.stdout, "")
                self.assertTrue(run.stderr.strip())
                self.assertNotIn("private-", run.stderr)

    def test_mixed_id_and_login_resolve_before_replay(self):
        complete = dict(id=5, login="private-person")
        partial = dict(login="PRIVATE-PERSON")
        for first, last in ((complete, partial), (partial, complete)):
            for event in ("release", "handoff", "claim"):
                with self.subTest(first_has_id="id" in first, event=event):
                    rows = [dict(notice(1, "claim"), user=first), dict(notice(2, event), user=last)]
                    result = reconcile(TASKS, rows, [ISSUE], [])
                    self.assertEqual(result, reconcile(TASKS, rows[::-1] * 2, [ISSUE], []))
                    self.assertNotIn("unmatched_" + event, reasons(result))
                    self.assertNotIn("multiple_claimants", reasons(result))
                    self.assertEqual("in_progress_without_activity" in reasons(result), event != "claim")
                    self.assertNotIn("private-", json.dumps(result))

    def test_reused_login_cannot_merge_or_release_distinct_accounts(self):
        rows = [dict(notice(1, "claim"), user=dict(id=5, login="private-alias")),
                dict(notice(2, "claim"), user=dict(id=6, login="PRIVATE-ALIAS")),
                dict(notice(3, "release"), user=dict(login="private-alias")),
                dict(notice(4, "claim"), user=dict(login="private-alias"))]
        result = reconcile(TASKS, rows, [ISSUE], [])
        self.assertEqual(result, reconcile(TASKS, rows[::-1], [ISSUE], []))
        overlap, = [r for r in result["review"] if r["reason"] == "multiple_claimants"]
        self.assertEqual((overlap["count"], overlap["comments"]), (2, [1, 2]))
        self.assertEqual([r["comment"] for r in result["review"] if r["reason"] == "ambiguous_claimant"],
                         [3, 4])
        self.assertNotIn("unmatched_release", reasons(result))
        self.assertNotIn("private-", json.dumps(result))

    def test_plain_task_thread_link_is_visible_but_never_a_review(self):
        row = dict(notice(8, "review"), body="See https://github.com/NightTrek/open-space-program/pull/87")
        result = reconcile(TASKS, [row], [ISSUE], [DRAFT])
        self.assertIn(dict(reason="untagged_pull_link", comment=8, pull=87, task=TASK, issue=34),
                      result["review"])
        self.assertTrue({"pull_link_unseen_on_board", "review", "review_time_unknown"}.isdisjoint(reasons(result)))
        for elsewhere in ("29", "35"):
            result = reconcile(TASKS, [dict(row, issue_url=board.API + elsewhere)], [ISSUE], [DRAFT])
            self.assertIn("pull_link_unseen_on_board", reasons(result))
            self.assertNotIn("untagged_pull_link", reasons(result))

    def test_reciprocal_plain_links_leave_activity_uncertain_only_on_their_thread(self):
        comment = dict(notice(8, "review"), body="PR #87")
        draft = dict(DRAFT, body="Refs #34")
        issues = [ISSUE, dict(ISSUE, number=35)]
        result = reconcile(TASKS, [comment], issues, [draft])
        self.assertIn(dict(reason="draft_without_task", pull=87), result["review"])
        self.assertNotIn(dict(reason="in_progress_without_activity", issue=34), result["review"])
        self.assertIn(dict(reason="activity_unknown", issue=34), result["review"])
        self.assertIn(dict(reason="in_progress_without_activity", issue=35), result["review"])
        self.assertTrue({"review", "review_time_unknown", "untagged_pull_link"}.isdisjoint(reasons(result)))

    def test_unrelated_or_hidden_references_do_not_pair_plain_links(self):
        for thread, text, body in [(29, "PR #87", "Refs #34"), (35, "PR #87", "Refs #34"),
                                   (34, "PR #88", "Refs #34"), (34, "PR #87", "Refs #35"),
                                   (34, "See <!-- PR #87 -->", "Refs #34"),
                                   (34, "PR #87", "Refs <!-- #34 -->")]:
            with self.subTest(thread=thread, text=text, body=body):
                comment = dict(notice(8, "review", issue=thread), body=text)
                result = reconcile(TASKS, [comment], [ISSUE], [dict(DRAFT, body=body)])
                self.assertIn("draft_without_task", reasons(result))
                self.assertIn("in_progress_without_activity", reasons(result))
                self.assertNotIn("activity_unknown", reasons(result))

    def test_keyed_review_preserves_uncertainty_about_a_pull_without_a_marker(self):
        issues = [ISSUE, dict(ISSUE, number=35)]
        for thread in (34, 29):
            with self.subTest(thread=thread):
                row = notice(1, "review", issue=thread, extra="PR #87")
                result = reconcile(TASKS, [row], issues, [dict(DRAFT, body="Refs #34")])
                self.assertIn("draft_without_task", reasons(result))
                self.assertIn(dict(reason="activity_unknown", issue=34), result["review"])
                self.assertNotIn(dict(reason="in_progress_without_activity", issue=34), result["review"])
                self.assertIn(dict(reason="in_progress_without_activity", issue=35), result["review"])
                self.assertNotIn("review_time_unknown", reasons(result))
        wrong = notice(2, "review", issue=35, extra="PR #87")
        for row, body in [(wrong, "Refs #34"), (notice(3, "review", extra="PR #88"), "Refs #34"),
                          (notice(4, "review", extra="PR #87"), "Refs #35")]:
            with self.subTest(comment=row["id"]):
                result = reconcile(TASKS, [row], issues, [dict(DRAFT, body=body)])
                self.assertNotIn("activity_unknown", reasons(result))

    def test_hidden_pull_is_not_a_review_link_and_hidden_issue_is_not_a_backlink(self):
        review = dict(notice(12, "review", extra="Reviewed <!-- PR #87 -->"),
                      created_at="2026-03-05T12:00:00Z")
        draft = dict(DRAFT, body=MARKER + "\nRefs <!-- #34 -->", updated_at="2026-03-05T12:01:00Z")
        result = reconcile(TASKS, [review], [ISSUE], [draft])
        self.assertIn("review", reasons(result))
        self.assertNotIn("pull_updated_after_review", reasons(result))
        self.assertIn("pull_link_unseen_on_board", reasons(result))
        self.assertIn("draft_missing_issue_link", reasons(result))

    def test_visible_references_survive_neighboring_hidden_links(self):
        review = dict(notice(12, "review", extra="Reviewed <!-- PR #88\nPR #89 --> PR #87"),
                      created_at="2026-03-05T12:00:00Z")
        drafts = [dict(DRAFT, number=n, body=MARKER + "\nRefs #34 <!-- #35 -->",
                       updated_at="2026-03-05T12:01:00Z") for n in (87, 88, 89)]
        result = reconcile(TASKS, [review], [ISSUE], drafts)
        self.assertEqual([r["pull"] for r in result["review"] if r["reason"] == "pull_updated_after_review"], [87])
        self.assertNotIn("draft_missing_issue_link", reasons(result))

    def test_ambiguous_notice_or_missing_feed_cannot_establish_a_stale_label(self):
        ambiguous = notice(2, "release", extra="Open-Orbit-Update claim")
        wanted = dict(ISSUE, labels=["help wanted"])
        for rows, issue, pulls in [([ambiguous], ISSUE, []), ([notice(1, "claim"), ambiguous], wanted, []),
                                   ([notice(1, "claim")], wanted, None)]:
            with self.subTest(label=issue["labels"], missing_pulls=pulls is None):
                result = reconcile(TASKS, rows, [issue], pulls)
                self.assertIn("activity_unknown", reasons(result))
                self.assertTrue({"help_wanted_with_activity", "in_progress_without_activity"}.isdisjoint(
                    reasons(result)))

    def test_issue_specific_uncertainty_and_incomplete_labels(self):
        issues = [ISSUE, dict(ISSUE, number=35)]
        result = reconcile(TASKS, [notice(3, "unknown")], issues, [])
        self.assertIn(dict(reason="activity_unknown", issue=34), result["review"])
        self.assertIn(dict(reason="in_progress_without_activity", issue=35), result["review"])
        for labels, reason in [(None, "missing_labels"), (["in progress", {}], "invalid_labels")]:
            result = reconcile(TASKS, [], [dict(ISSUE, labels=labels)], [])
            self.assertIn(reason, reasons(result))
            self.assertNotIn("in_progress_without_activity", reasons(result))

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
