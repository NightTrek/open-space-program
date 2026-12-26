"""Offline examples, randomized comparison and an optional synthetic planning exercise."""
import argparse
import io
import json
from pathlib import Path
import platform
import random
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest

from parallel import activity, announcements
from work.batches import plan
from work.graph import recorded, validate
from work.scopes import overlap


def task(key, *paths, needs=(), done=False):
    item = dict(id=key, goal="LAB", accept="exercise", paths=list(paths), needs=list(needs))
    if done:
        item.update(status="done", evidence=dict(revision="x", command="never-run", result="example"))
    return item


def evaluate(items, claims=None, pulls=None, **options):
    prior = validate(items, "LAB")
    notices = announcements(io.StringIO(json.dumps(pulls))) if pulls is not None else None
    return plan({t["id"]: t for t in items}, prior, claims or {}, notices, **options)


class Batches(unittest.TestCase):
    def setUp(self):
        self.items = [
            task("M1-A", "core/flight", done=True),
            task("M1-B", "core/flight/engine", "test/power.gd", needs=["M1-A"]),
            task("M1-C", "core/flight/nav", needs=["M1-A"]),
            task("M2-A", "core/flight", needs=["M1-B", "M1-C"]),
            task("M2-B", "core/flight/nav/ui", needs=["M2-A"]),
            task("M1-D", "core/flightdeck")
        ]

    def test_selected_joins_are_conditional_and_order_independent(self):
        result = evaluate(self.items)
        self.assertEqual(result["ready"], ["M1-B", "M1-C", "M1-D"])
        self.assertEqual(result["batch"], result["ready"])
        self.assertEqual(result["next_if_batch_recorded"], ["M2-A"])
        self.assertEqual(result["excluded"]["M2-A"], {"needs": ["M1-B", "M1-C"]})
        self.assertEqual(result, evaluate(self.items[::-1]))
        self.assertEqual(evaluate(self.items, selected=["M1-B", "M2-A"])["next_if_batch_recorded"], [])
        self.assertEqual(evaluate(self.items, milestone="M2")["batch"], [])
        self.assertEqual(evaluate(self.items, milestone="M1")["next_if_batch_recorded"], [])
        self.assertEqual(evaluate(self.items, summary=True)["batch"], 3)
        for option in (dict(milestone="M0"), dict(selected=["unknown"]), dict(selected=[])):
            with self.assertRaises(ValueError):
                evaluate(self.items, **option)

    def test_original_claim_paths_and_recorded_claims_keep_their_coverage(self):
        claims = {
            "M1-A": dict(paths=["core/flight/nav/sensor.gd"], handoff="PRIVATE"),
            "M1-D": dict(paths=["old/label"]),
            "PRIVATE": dict(paths=["test/"], agent="PRIVATE")
        }
        result = evaluate(self.items, claims=claims)
        self.assertEqual(result["batch"], [])
        self.assertEqual(result["excluded"]["M1-C"]["claims"], ["M1-A"])
        self.assertEqual(result["excluded"]["M1-D"]["claims"], ["M1-D"])
        self.assertEqual(result["excluded"]["M1-B"]["unknown_claims"], 1)
        self.assertEqual(result["claims"]["recorded"], ["M1-A"])
        self.assertEqual(result["claims"]["changed_paths"], ["M1-A", "M1-D"])
        self.assertEqual(result["claims"]["unknown"], 1)
        self.assertNotIn("PRIVATE", json.dumps(result))

    def test_public_hints_never_change_local_eligibility(self):
        rows = [
            dict(number=4, head={"ref": "work/M1-A"}, body="Open-Orbit-Task PRIVATE"),
            dict(number=5, body="Open-Orbit-Task M1-C", draft=True),
            dict(number=7, state="closed", branch="work/M1-B"),
            dict(number=9, paths=["test"], title="Open-Orbit-Task M1-B", user="PRIVATE")
        ]
        result = evaluate(self.items, pulls=[rows, [rows[1]]])
        self.assertEqual(result["ready"], ["M1-B", "M1-C", "M1-D"])
        self.assertEqual(result["batch"], ["M1-B", "M1-D"])
        self.assertEqual(result["next_if_batch_recorded"], [])
        self.assertEqual(result["excluded"]["M1-C"]["markers"], [5])
        self.assertEqual(result["pulls"]["recorded_markers"], {"M1-A": [4]})
        self.assertEqual(result["pulls"]["unknown_markers"], [4])
        self.assertEqual(result["pulls"]["no_marker"], [9])
        self.assertEqual(result["pulls"]["open"], 3)
        self.assertNotIn("PRIVATE", json.dumps(result))

    def test_open_files_cover_both_rename_names_and_report_unmatched_indices(self):
        rows = [dict(number=15, branch="work/M1-A", files=[
            dict(status="renamed", filename="core/flight/engine/part.gd", previous_filename="core/flight/nav"),
            dict(filename="elsewhere/PRIVATE", status="removed"),
        ]), dict(number=16, files=[dict(path="more/PRIVATE"), "core/flight/engine/sub"]),
                dict(number=15, files=[dict(filename="test/power.gd", previous_filename="old/PRIVATE")])]
        result = evaluate(self.items, pulls=rows)
        self.assertEqual(result["batch"], ["M1-D"])
        self.assertEqual(result["excluded"]["M1-B"]["files"], [15, 16])
        self.assertEqual(result["excluded"]["M1-C"]["files"], [15])
        self.assertEqual(result["pulls"]["unmatched_files"], [
            dict(number=15, record=1, file=2, field="filename"),
            dict(number=15, record=2, file=1, field="previous_filename"),
            dict(number=16, record=1, file=1, field="path")
        ])
        self.assertNotIn("PRIVATE", json.dumps(result))

    def test_external_blockers_still_apply_to_the_conditional_wave(self):
        rows = [task("M1-a", "one"), task("M1-b", "two", needs=["M1-a"])]
        for opts, reason in [(dict(claims={"M1-b": dict(paths=["two"])}), "claims"),
                             (dict(pulls=[dict(number=7, files=["two/item"])]), "files")]:
            result = evaluate(rows, **opts)
            self.assertEqual(result["batch"], ["M1-a"])
            self.assertEqual(result["next_if_batch_recorded"], [])
            self.assertIn(reason, result["excluded"]["M1-b"])

    def test_completed_child_cannot_conceal_an_unproven_parent(self):
        rows = [task("A", "a", done=True), task("B", "b", needs=["A"], done=True),
                task("C", "c", needs=["B"])]
        rows[0]["evidence"]["command"] = ""
        result = evaluate(rows)
        self.assertEqual(result["batch"], ["A"])
        self.assertEqual(result["missing_evidence"], ["A"])
        self.assertEqual(result["recorded_gaps"], {"B": ["A"]})
        self.assertEqual(result["excluded"]["C"], {"needs": ["B"]})
        self.assertEqual(result["next_if_batch_recorded"], ["C"])

    def test_long_chain_with_one_missing_root_reported_by_direct_edges(self):
        size = 2048
        rows = [task(f"W-{i}", "one", needs=[f"W-{i - 1}"] if i else (), done=0 < i < size - 1)
                for i in reversed(range(size))]
        result = evaluate(rows)
        self.assertEqual(result["batch"], ["W-0"])
        self.assertEqual(result["next_if_batch_recorded"], [f"W-{size - 1}"])
        self.assertEqual(result["recorded_gaps"], {f"W-{i}": [f"W-{i - 1}"] for i in range(1, size - 1)})

    def test_scale_exercise_and_summary(self):
        scale = measure(20)
        self.assertEqual((scale["batch"], scale["next"]), (8, 8))
        self.assertEqual(scale["broad_matches"], 400)
        notices = [dict(number=i, branch="work/M1-C", files=["core", "unknown"]) for i in range(1, 21)]
        full = evaluate(self.items, pulls=notices)
        brief = evaluate(self.items, pulls=notices, summary=True)
        for key in ("done", "ready", "excluded", "batch", "next_if_batch_recorded"):
            self.assertEqual(brief[key], len(full[key]))
        self.assertEqual(brief["reasons"], dict(files=3, markers=1, needs=2))
        self.assertEqual(brief["pulls"]["unmatched_files"], 20)

    def test_randomized_matches_independent_closure_and_path_pairs(self):
        rng = random.Random(4904)
        for case in range(120):
            items, ancestors, writers = [], {}, {}
            for n in range(rng.randrange(2, 30)):
                key, path = f"T-{n}", f"features/{rng.randrange(10)}"
                needs = set(rng.sample(list(ancestors), rng.randrange(min(n, 3) + 1)))
                if path in writers:
                    needs.add(writers[path])
                ancestors[key] = needs.union(*(ancestors[k] for k in needs))
                writers[path] = key
                items.append(task(key, path, f"tests/{key}.gd", needs=sorted(needs), done=rng.random() < 0.4))
            all_ids = set(ancestors)
            done = {item["id"] for item in items if recorded(item)}
            scopes = {item["id"]: item["paths"] for item in items}
            claims = {item["id"]: {"paths": [f"features/{rng.randrange(10)}/leaf"]}
                      for item in items if rng.random() < .08}
            markers = {item["id"] for item in items if rng.random() < .14}
            files = [f"features/{rng.randrange(10)}/file"]
            rows = [dict(number=1, body="Open-Orbit-Task " + " ".join(sorted(markers)), files=files)]

            def independent(completed):
                return {k for k in all_ids - completed if ancestors[k] <= completed and k not in claims
                        and not any(overlap(row["paths"], scopes[k]) for row in claims.values())
                        and not any(overlap(scopes[m], scopes[k]) for m in markers - done)
                        and not overlap(files, scopes[k])}

            expected = independent(done)
            expected_next = independent(done | expected)
            rng.shuffle(items)
            result = evaluate(items, claims, rows)
            with self.subTest(case=case):
                self.assertEqual(result["batch"], sorted(expected))
                self.assertEqual(result["next_if_batch_recorded"], sorted(expected_next))
                for batch in [expected, expected_next]:
                    self.assertFalse(any(overlap(scopes[a], scopes[b]) for a in batch for b in batch if a < b))


class Command(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for name in ("docs", "tasks", "tools"):
            (self.root / name).mkdir()
        for name in ("parallel.py", "pulls.py", "board.py"):
            shutil.copyfile(Path(__file__).with_name(name), self.root / "tools" / name)
        shutil.copytree(Path(__file__).with_name("work"), self.root / "tools/work")
        (self.root / "docs/example.md").write_text("LAB", encoding="utf-8")
        self.tasks = self.root / "tasks/work.json"
        self.tasks.write_text(json.dumps([task("M1-A", "core"), task("M1-B", "ui"), task("M2-A", "tests")]))
        self.board = self.root / "PRIVATE.sqlite3"

    def run_plan(self, *args, text="", ok=True):
        result = subprocess.run([sys.executable, "-B", "tools/parallel.py", *args],
                                text=True, capture_output=True, input=text, cwd=self.root)
        self.assertEqual(result.returncode == 0, ok, result.stderr)
        self.assertNotIn("PRIVATE", result.stdout + result.stderr)
        self.assertNotIn(str(self.root), result.stdout + result.stderr)
        self.assertNotIn("Traceback", result.stderr)
        return json.loads(result.stdout) if ok else result.stderr

    def test_read_only_board_and_stream_across_subset(self):
        db = sqlite3.connect(self.board)
        db.execute("CREATE TABLE claims(id TEXT PRIMARY KEY, data TEXT NOT NULL)")
        db.execute("INSERT INTO claims VALUES (?, ?)", ("M2-A", json.dumps(dict(
            paths=["core/flight"], agent="PRIVATE", worktree="PRIVATE", branch="PRIVATE", handoff="PRIVATE"))))
        db.commit()
        db.close()
        before = self.board.read_bytes()
        rows = [dict(number=3, branch="work/M1-B"), dict(number=1, files=["elsewhere/PRIVATE"])]
        flags = ("--milestone", "M1", "--board", self.board, "--pulls")
        result = self.run_plan(*flags, "-", text="\n".join(map(json.dumps, rows)))
        self.assertEqual(result["batch"], [])
        self.assertEqual(result["ready"], ["M1-B"])
        self.assertEqual(result["excluded"]["M1-A"], {"claims": ["M2-A"]})
        source = self.root / "PRIVATE.json"
        source.write_text(json.dumps(rows))
        self.assertEqual(self.run_plan(*flags, source), result)
        self.assertEqual(self.board.read_bytes(), before)
        self.assertFalse(list(self.root.glob("*.sqlite3-*")))

    def test_conversations_cannot_change_a_plan(self):
        items = [dict(task("M1-A", "core"), issue=33), dict(task("M1-B", "ui"), issue=34),
                 dict(task("M2-A", "tests"), issue=35), dict(task("M1-C", "tools"), issue=36)]
        self.tasks.write_text(json.dumps(items))
        api = "https://api.github.com/repos/NightTrek/open-space-program/issues/"
        def row(n, thread, note):
            return dict(id=n, issue_url=api + str(thread), body=note, user={"login": "PRIVATE"})
        posts = [row(3, 33, "Open-Orbit-Task M1-A\nOpen-Orbit-Update claim"),
                 row(4, 33, "informal update, PRIVATE"),
                 row(5, 29, "Open-Orbit-Task M1-B\nOpen-Orbit-Update complete\n$(PRIVATE)"),
                 row(6, 35, "Open-Orbit-Task M1-C\nOpen-Orbit-Update claim"),
                 row(7, 29, "Open-Orbit-Task M2-A\nOpen-Orbit-Update blocked"),
                 row(8, 29, "PRIVATE")]
        flag = ("--milestone", "M1", "--board", self.board)
        baseline = self.run_plan(*flag)
        result = self.run_plan(*flag, "--comments", "-", text=json.dumps([posts, posts[::-1]]))
        advice = result.pop("discussion")
        self.assertEqual(result, baseline)
        self.assertEqual(advice["batch_with_activity"], ["M1-A", "M1-B"])
        self.assertEqual(advice["batch_without_activity"], ["M1-C"])
        self.assertEqual(set(advice["mentioned"]), {"M1-A", "M1-B"})
        a, b = [advice["mentioned"][i] for i in ("M1-A", "M1-B")]
        self.assertTrue(a["last_comment"].endswith("/33#issuecomment-4"))
        self.assertEqual(a["last_notice"]["event"], "claim")
        self.assertEqual(b["last_notice"]["event"], "complete")
        self.assertTrue(b["last_notice"]["url"].endswith("/29#issuecomment-5"))
        self.assertFalse(self.board.exists())

        source = self.root / "PRIVATE.json"
        source.write_text(json.dumps(posts[::-1]))
        pulls = json.dumps([dict(number=7, branch="work/M1-B")])
        combined = self.run_plan(*flag, "--comments", source, "--pulls", "-", text=pulls)
        self.assertEqual(combined["discussion"]["batch_with_activity"], ["M1-A"])
        self.assertEqual(combined["batch"], ["M1-A", "M1-C"])
        summary = self.run_plan(*flag, "--comments", source, "--summary", "--pulls", "-", text=pulls)
        self.assertEqual(summary["discussion"], {"mentioned": 2, "batch_with_activity": 1,
                                                "batch_without_activity": 1})
        self.assertEqual(summary["batch"], 2)

    def test_input_streams_are_independent_and_private(self):
        self.run_plan("--comments", "-", "--pulls", "-", text="[]", ok=False)
        self.run_plan("--comments", "PRIVATE", ok=False)
        for text in ["{PRIVATE", '"PRIVATE"', '[{"id":true,"issue_url":"PRIVATE","body":"PRIVATE"}]']:
            self.run_plan("--comments", "-", text=text, ok=False)
        result = self.run_plan("--comments", "-", text="[]")
        self.assertEqual(result["discussion"]["mentioned"], {})
        self.assertEqual(result["discussion"]["batch_without_activity"], result["batch"])
        public = "https://api.github.com/repos/NightTrek/open-space-program/issues/29"
        post = dict(id=45, issue_url=public, body="Open-Orbit-Task M1-A\nOpen-Orbit-Update claim")
        result = self.run_plan("--comments", "-", text=json.dumps(post))
        self.assertEqual(result["discussion"]["batch_with_activity"], ["M1-A"])

    def test_absent_board_and_no_pr_input(self):
        result = self.run_plan("--task", "M1-B", "M2-A", "--task", "M1-B", "--board", self.board)
        self.assertEqual(result["batch"], ["M1-B", "M2-A"])
        self.assertFalse(result["pulls"]["supplied"])
        self.assertFalse(self.board.exists())

    def test_malformed_data_never_echoes_local_or_external_details(self):
        for text in ['{PRIVATE', '{"number":4,"body":{}}', '{"number":5,"files":"PRIVATE"}']:
            self.run_plan("--pulls", "-", text=text, ok=False)
        for entry in ["../PRIVATE", {"status": "renamed", "filename": "PRIVATE"},
                      {"path": "ui", "filename": "PRIVATE"}, {"changeType": "RENAMED", "path": "PRIVATE"}]:
            message = self.run_plan("--pulls", "-", text=json.dumps(dict(number=15, files=[entry])), ok=False)
            self.assertIn("15", message)
            self.assertIn("file 1", message)
        self.run_plan("--pulls", "PRIVATE.json", ok=False)
        self.run_plan("--pulls", "", ok=False)
        self.run_plan("--task", "PRIVATE", ok=False)
        self.board.write_bytes(b"PRIVATE")
        self.run_plan("--board", self.board, ok=False)
        self.tasks.write_text(json.dumps([task("first", "PRIVATE"), task("second", "PRIVATE/file")]))
        self.run_plan(ok=False)

    def test_malformed_board(self):
        db = sqlite3.connect(self.board)
        db.execute("CREATE TABLE claims(id TEXT, data)")
        db.execute("INSERT INTO claims VALUES ('PRIVATE', NULL)")
        db.commit()
        db.close()
        self.run_plan("--board", self.board, ok=False)


def measure(width):
    """Five sequential writers per independent module. Include a separate dense PR case."""
    data = {"python": platform.python_version(), "tasks": 5 * width, "lanes": width}

    def timed(stage, run):
        cpu, wall = time.process_time(), time.perf_counter()
        value = run()
        data[stage] = dict(cpu_s=round(time.process_time() - cpu, 4), wall_s=round(time.perf_counter() - wall, 4))
        return value

    items, claims, notices = [], {}, io.StringIO()
    for i in range(width):
        paths = [f"modules/{i}", f"tests/{i}.gd"]
        for stage in range(5):
            needs = [f"W{stage - 1}-{i}"] if stage else []
            items.append(task(f"W{stage}-{i}", *paths, needs=needs, done=stage == 0))
        if i % 5 == 0:
            claims[f"W1-{i}"] = {"paths": paths}
        elif i % 5 in (1, 3):
            stage = 1 if i % 5 == 1 else 0
            print(json.dumps(dict(number=i + 1, branch=f"work/W{stage}-{i}")), file=notices)
        elif i % 5 == 2:
            change = dict(status="renamed", filename=f"moved/{i}", previous_filename=f"modules/{i}/member.gd")
            print(json.dumps(dict(number=i + 1, files=[change])), file=notices)
    tasks = {item["id"]: item for item in items}
    for i in range(0, width, 2):
        tasks[f"W1-{i}"]["issue"] = 100 + i
    prior = timed("validate", lambda: validate(items, "LAB"))
    def conversation():
        issues = "https://api.github.com/repos/NightTrek/open-space-program/issues/"
        for i in range(width):
            issue = 29 if i % 2 else 100 + i
            note = dict(id=i + 1, issue_url=issues + str(issue),
                        body=f"Open-Orbit-Task W1-{i}\nOpen-Orbit-Update progress\nPRIVATE")
            yield json.dumps(note)
            if i % 4 == 0:
                yield json.dumps(note)
            yield json.dumps(dict(id=width + i + 1, issue_url=issues + "29", body="PRIVATE"))

    comments = timed("comments", lambda: activity(tasks, conversation()))
    if (len(comments) != width or "PRIVATE" in str(comments)
            or any(row["last_notice"]["event"] != "progress" for row in comments.values())
            or any(bool(comments[f"W1-{i}"]["last_comment"]) != (i % 2 == 0) for i in range(width))):
        raise AssertionError("Unexpected conversation coverage")
    data.update(mentions=len(comments), comment_rows=2 * width + len(range(0, width, 4)))
    notices.seek(0)
    full = timed("plan", lambda: plan(tasks, prior, claims, announcements(notices), activity=comments))
    if full["discussion"]["batch_with_activity"] != full["batch"]:
        raise AssertionError("Conversation must be visible without changing the batch")
    free = [i for i in range(width) if i % 5 in (3, 4)]
    if (full["batch"] != sorted(f"W1-{i}" for i in free)
            or full["next_if_batch_recorded"] != sorted(f"W2-{i}" for i in free)
            or len(full["ready"]) != width - len(claims)
            or full["pulls"]["open"] != width - len(claims) - len(range(4, width, 5))
            or len(full["pulls"]["unmatched_files"]) != len(range(2, width, 5))
            or len(full["pulls"]["recorded_markers"]) != len(range(3, width, 5))):
        raise AssertionError("Unexpected mixed start or conditional batch")
    data.update(claims=len(claims), open=full["pulls"]["open"], ready=len(full["ready"]),
                batch=len(full["batch"]), next=len(full["next_if_batch_recorded"]))
    del full
    notices = (json.dumps(dict(number=i + 1, files=["modules"])) for i in range(width))
    broad = timed("broad_summary", lambda: plan(tasks, prior, {}, announcements(notices), summary=True))
    if broad["batch"] or broad["next_if_batch_recorded"] or broad["reasons"]["files"] != width:
        raise AssertionError("A broad change must affect every module")
    data.update(broad_matches=width * width)
    return data


if __name__ == "__main__":
    if sys.argv[1:2] == ["--measure"]:
        parser = argparse.ArgumentParser(description=measure.__doc__)
        parser.add_argument("--measure", type=int, required=True, metavar="LANES")
        args = parser.parse_args()
        if args.measure <= 0:
            parser.error("Use a positive number of lanes.")
        print(json.dumps(measure(args.measure), sort_keys=True))
    else:
        unittest.main()
