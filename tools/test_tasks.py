import concurrent.futures
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from tasks import validate


class TaskGraphTests(unittest.TestCase):
    def setUp(self):
        self.items = [
            dict(id="A", goal="NAV-04", paths=["core/"], needs=[], accept="first"),
            dict(id="B", goal="NAV-04", paths=["ui/"], needs=[], accept="second"),
            dict(id="C", goal="NAV-04", paths=["core/demo.gd"], needs=["A"], accept="third"),
        ]

    def test_serial_scope(self):
        self.assertEqual(validate(self.items, "NAV-04")["C"], {"A"})

    def test_parallel_scope(self):
        self.items[2]["needs"] = []
        with self.assertRaisesRegex(ValueError, "overlap"):
            validate(self.items, "NAV-04")

    def test_cycle(self):
        self.items[0]["needs"] = ["C"]
        with self.assertRaisesRegex(ValueError, "cycle"):
            validate(self.items, "NAV-04")

    def test_missing_dependency(self):
        self.items[0]["needs"] = ["Z"]
        with self.assertRaisesRegex(ValueError, "missing dependency"):
            validate(self.items, "NAV-04")

    def test_missing_goal(self):
        with self.assertRaisesRegex(ValueError, "missing requirement"):
            validate(self.items, "UI-01")

    def test_path_escape(self):
        self.items[0]["paths"] = ["../other"]
        with self.assertRaisesRegex(ValueError, "invalid scope"):
            validate(self.items, "NAV-04")


class CoordinationTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "first"
        self.other = self.root.parent / "second"
        self.env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")
        for key in ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE"):
            self.env.pop(key, None)
        for folder in ("tools", "docs", "tasks"):
            (self.root / folder).mkdir(parents=True)
        shutil.copyfile(Path(__file__).with_name("tasks.py"), self.root / "tools/tasks.py")
        (self.root / "docs/example.md").write_text("## NAV-04 · Approach\n")
        self.tasks = [
            dict(id="M1-01", goal="NAV-04", paths=["ship/"], needs=[], accept="first",
                 status="done", evidence=dict(revision="abc", command="check", result="passed")),
            dict(id="M1-02", goal="NAV-04", paths=["deck/"], needs=[], accept="second"),
            dict(id="M2-01", goal="NAV-04", paths=["ship/dock.gd"], needs=["M1-01"], accept="third"),
            dict(id="M2-02", goal="NAV-04", paths=["program/"], needs=["M1-02", "M2-01"], accept="last"),
        ]
        self.manifests(self.root)

    def manifests(self, root):
        for index, records in enumerate((self.tasks[:2], self.tasks[2:]), start=1):
            (root / f"tasks/m{index}.json").write_text(json.dumps(records))

    def tool(self, *args, root=None, ok=True):
        result = subprocess.run([sys.executable, (root or self.root) / "tools/tasks.py", *args],
                                capture_output=True, text=True, env=self.env)
        if ok:
            self.assertEqual(result.returncode, 0, result.stderr)
            return json.loads(result.stdout)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertNotIn("Traceback", result.stderr)
        return result.stderr

    def init_worktrees(self):
        def git(*args):
            subprocess.run(["git", "-C", self.root, *args], env=self.env, check=True,
                           stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        git("init", "-q")
        git("add", "tools", "docs", "tasks")
        git("-c", "user.name=Task test", "-c", "user.email=local@example.invalid",
            "commit", "-qm", "test tasks")
        git("worktree", "add", "-qb", "worker", self.other)

    def test_graph_from_archive(self):
        self.assertEqual(self.tool(), {"ready": ["M1-02", "M2-01"]})
        self.assertEqual(self.tool("ready", "--milestone", "M2"), {"ready": ["M2-01"]})
        self.assertEqual(self.tool("show", "M1-01")["evidence"]["result"], "passed")
        self.assertEqual(self.tool("status")["waiting"]["M2-02"], ["M1-02", "M2-01"])
        self.assertIn("Git", self.tool("claim", "M1-02", "--agent", "a", ok=False))

    def test_legacy_frontier_and_diagnostics(self):
        self.assertEqual(self.tool("M1-01"), {"ready": ["M1-02"]})
        self.assertIn("Unknown", self.tool("show", "unknown", ok=False))
        self.assertIn("Unknown", self.tool("unknown", ok=False))

    def test_gate_opens_when_both_milestones_supply_evidence(self):
        for task in self.tasks[1:3]:
            task.update(status="done", evidence=self.tasks[0]["evidence"].copy())
        self.manifests(self.root)
        self.assertEqual(self.tool("ready")["ready"], ["M2-02"])
        self.assertEqual(self.tool("show", "M2-02")["status"], "ready")
        self.assertEqual(self.tool("status", "--milestone", "M2")["done"], ["M2-01"])

    def test_unverified_completion(self):
        del self.tasks[0]["evidence"]
        self.manifests(self.root)
        status = self.tool("status")
        self.assertNotIn("M1-01", status["done"])
        self.assertIn("M1-01", status["missing_evidence"])
        self.assertNotIn("M2-01", self.tool("ready")["ready"])

    @unittest.skipUnless(shutil.which("git"), "worktree checks need Git")
    def test_cross_worktree_claim_race_and_release(self):
        self.init_worktrees()

        def run_claim(root):
            return subprocess.run([sys.executable, root / "tools/tasks.py", "claim", "M1-02",
                                   "--agent", root.name], capture_output=True, text=True, env=self.env)

        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            outcomes = list(pool.map(run_claim, [self.root, self.other]))
        self.assertEqual(sum(r.returncode == 0 for r in outcomes), 1, outcomes)
        winner = self.root if outcomes[0].returncode == 0 else self.other
        loser = self.other if winner == self.root else self.root
        self.assertIn("conflict", outcomes[1 if winner == self.root else 0].stderr.lower())
        active = self.tool("show", "M1-02", root=loser)["claim"]
        self.assertEqual(active["agent"], winner.name)
        self.assertEqual(active["paths"], ["deck/"])
        self.assertTrue(active["base"])
        self.assertEqual(self.tool("ready", root=loser)["ready"], ["M2-01"])
        self.tool("release", "M1-02", "--agent", loser.name, root=loser, ok=False)
        self.assertNotIn("M1-02", self.tool()["ready"])
        self.tool("release", "M1-02", "--agent", winner.name, root=winner)
        self.assertIn("M1-02", self.tool(root=loser)["ready"])
        self.tool("release", "M1-02", "--agent", winner.name, root=winner, ok=False)

    @unittest.skipUnless(shutil.which("git"), "worktree checks need Git")
    def test_local_claims_do_not_change_tracked_files(self):
        self.init_worktrees()
        self.tool("status")
        self.assertFalse((self.root / ".git/osp-claims.sqlite3").exists())
        claim = self.tool("claim", "M2-01", "--handoff", "after test", root=self.other)["claimed"]
        self.assertEqual(claim["branch"], "worker")
        self.assertEqual(claim["handoff"], "after test")
        self.assertEqual(self.tool("show", "M2-01")["status"], "claimed")
        self.tool("release", "M2-01", root=self.other)
        for root in (self.root, self.other):
            changes = subprocess.check_output(["git", "-C", root, "status", "--porcelain"],
                                              text=True, env=self.env)
            self.assertEqual(changes, "")

    @unittest.skipUnless(shutil.which("git"), "worktree checks need Git")
    def test_divergent_branch_scopes_and_stale_claim(self):
        self.init_worktrees()
        self.tool("claim", "M1-02", "--agent", "a")
        self.tasks[1]["paths"] = ["changed/"]
        self.tasks[1]["id"] = "M1-12"
        self.tasks[3]["needs"][0] = "M1-12"
        self.tasks[2]["paths"] = ["deck/control.gd"]
        self.manifests(self.other)
        self.assertEqual(self.tool("ready", root=self.other)["ready"], ["M1-12"])
        self.assertIn("M1-02", self.tool("claim", "M2-01", "--agent", "b", root=self.other, ok=False))
        self.tool("claim", "M1-12", "--agent", "b", root=self.other)
        self.assertEqual(len(self.tool("status")["claims"]), 2)
        self.tool("release", "M1-02", "--agent", "a", root=self.other)
        self.assertIn("M2-01", self.tool("ready", root=self.other)["ready"])


if __name__ == "__main__":
    unittest.main()
