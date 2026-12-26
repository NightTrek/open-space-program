"""Reservation identity, rollback, old boards and independent writer transactions."""
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import shutil
import sqlite3
import subprocess
import sys
import tempfile
from threading import Barrier
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from work import claims, ledger


TASK = dict(id="Port", paths=["ship/wing"], needs=[], goal="BUILD", accept="flight")


class Board(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.path = self.root / "shared.db"

    def claim(self, guarded=True):
        args = SimpleNamespace(command="claim", task="Port", agent="blue", board=self.path,
                               handoff="trial", guarded=guarded)
        with patch.object(claims, "git", new=lambda *args: "fixed"):
            return claims.change_claim(self.path, args, {"Port": TASK})["claimed"]

    def release(self, generation=None, agent="blue"):
        args = SimpleNamespace(command="release", task="Port", agent=agent, generation=generation)
        return claims.change_claim(self.path, args, {})

    def test_delayed_release_after_identical_reissue(self):
        with patch.object(claims, "datetime") as clock:
            clock.now.return_value = datetime(2026, 1, 1, tzinfo=timezone.utc)
            first = self.claim()
            self.release(first.get("generation"))
            second = self.claim()
        with self.assertRaisesRegex(ValueError, "generation"):
            self.release(first.get("generation"))
        self.assertNotEqual(first["generation"], second["generation"])
        self.assertEqual(dict(first, generation=second["generation"]), second)
        self.assertEqual(claims.read_claims(self.path), {"Port": second})
        self.assertEqual(self.release(second["generation"]), {"released": "Port"})

    def test_reusing_a_receipt_as_input_never_reuses_its_generation(self):
        first = self.claim()
        original = first["generation"]
        self.release(original)
        with ledger.transaction(self.path) as db:
            fresh = ledger.acquire(db, first)["claimed"]
        self.assertEqual(first["generation"], original)
        self.assertNotEqual(fresh["generation"], original)
        with self.assertRaisesRegex(ValueError, "generation"):
            self.release(original)
        self.release(fresh["generation"])

    def test_guard_does_not_fall_back_to_label(self):
        row = self.claim()
        for token in (None, "", "stale"):
            with self.subTest(token=token), self.assertRaisesRegex(ValueError, "generation"):
                self.release(token)
        with self.assertRaisesRegex(ValueError, "belongs to blue"):
            self.release(row["generation"], "red")
        self.assertEqual(claims.read_claims(self.path), {"Port": row})
        self.release(row["generation"])
        old = self.claim(guarded=False)
        self.assertNotIn("generation", old)
        with self.assertRaisesRegex(ValueError, "generation"):
            self.release(row["generation"])
        self.assertEqual(claims.read_claims(self.path), {"Port": old})
        self.assertEqual(self.release(), {"released": "Port"})

    def test_rollback_restores_generation_and_prefixes(self):
        row = self.claim()
        with self.assertRaisesRegex(RuntimeError, "abort"):
            with ledger.transaction(self.path) as db:
                ledger.release(db, "Port", "blue", generation=row["generation"])
                self.assertEqual(claims.read_rows(db), {})
                raise RuntimeError("abort")
        self.assertEqual(claims.read_claims(self.path), {"Port": row})
        with ledger.transaction(self.path) as db:
            self.assertEqual(ledger.conflicts(db, dict(id="Other", paths=["ship"])), ["Port"])
        self.release(row["generation"])

    def test_waiting_release_compares_under_the_writer_lock(self):
        original = self.claim()
        rendezvous = Barrier(2)

        def delayed():
            rendezvous.wait()
            self.release(original["generation"])

        with ThreadPoolExecutor(1) as pool:
            with ledger.transaction(self.path) as db:
                ledger.release(db, "Port", "blue", generation=original["generation"])
                replacement = ledger.acquire(db, dict(TASK, agent="blue"), guarded=True)["claimed"]
                retry = pool.submit(delayed)
                rendezvous.wait()
                self.assertEqual(claims.read_claims(self.path), {"Port": original})
            with self.assertRaisesRegex(ValueError, "generation"):
                retry.result()
        self.assertEqual(claims.read_claims(self.path), {"Port": replacement})

    def test_concurrent_correct_releases_have_one_winner(self):
        row = self.claim()
        start = Barrier(2)

        def submit(_):
            start.wait()
            try:
                return self.release(row["generation"])
            except ValueError as exc:
                return str(exc)

        with ThreadPoolExecutor(2) as pool:
            results = list(pool.map(submit, range(2)))
        self.assertCountEqual(results, [{"released": "Port"}, "No local claim for Port"])
        self.assertEqual(claims.read_claims(self.path), {})

    @unittest.skipUnless(shutil.which("git"), "ephemeral CLI project requires Git")
    def test_new_process_different_base_and_retired_task(self):
        root = self.root / "work"
        for folder in ("tools", "docs", "tasks"):
            (root / folder).mkdir(parents=True)
        tools = Path(__file__).parent
        shutil.copyfile(tools / "tasks.py", root / "tools/tasks.py")
        shutil.copytree(tools / "work", root / "tools/work")
        (root / "docs/build.md").write_text("BUILD", encoding="utf-8")
        env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")
        for key in ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE"):
            env.pop(key, None)

        def git(*args):
            subprocess.run(["git", "-c", "user.name=Board test", "-c",
                            "user.email=board@example.invalid", *args],
                           env=env, check=True, capture_output=True, cwd=root)

        def revision(**changes):
            (root / "tasks/task.json").write_text(json.dumps(dict(TASK, **changes)), encoding="utf-8")
            git("add", "tasks")
            git("commit", "-qm", "change task")

        def cli(command, *args, fail=False):
            proc = subprocess.run([sys.executable, "-B", "tools/tasks.py", command, "Port",
                                   "--board", str(self.path), "--agent", "blue", *args],
                                  text=True, capture_output=True, env=env, cwd=root)
            if fail:
                self.assertNotEqual(proc.returncode, 0)
                self.assertIn("generation", proc.stderr)
                self.assertNotIn("Traceback", proc.stderr)
                return
            self.assertEqual(proc.returncode, 0, proc.stderr)
            return json.loads(proc.stdout)

        git("init", "-q")
        revision()
        old = cli("claim", "--guarded")["claimed"]
        cli("release", "--generation", old["generation"])
        revision(paths=["ship/fin"])
        fresh = cli("claim", "--guarded")["claimed"]
        self.assertNotEqual(old["base"], fresh["base"])
        self.assertNotEqual(old["generation"], fresh["generation"])
        self.assertNotIn("worktree", fresh)
        revision(id="New")
        cli("release", "--generation", old["generation"], fail=True)
        cli("release", fail=True)
        self.assertEqual(claims.read_claims(self.path), {"Port": fresh})
        cli("release", "--generation", fresh["generation"])
        self.assertEqual(claims.read_claims(self.path), {})


def old_board(db):
    """Previous indexed schema, with one indexed and one pending legacy claim."""
    db.executescript("""
        CREATE TABLE claims (id TEXT PRIMARY KEY, data TEXT NOT NULL);
        CREATE TABLE claim_paths (id TEXT, path TEXT, leaf INTEGER, PRIMARY KEY (id, path, leaf));
        CREATE INDEX by_scope ON claim_paths (path, leaf, id);
        CREATE TABLE changed_claims (id TEXT PRIMARY KEY);
    """)
    db.execute("INSERT INTO claims VALUES ('Keep', ?)", (json.dumps(dict(agent="green", paths=["deck"])),))
    db.execute("INSERT INTO claim_paths VALUES ('Keep', 'deck', 1)")
    for event, ref in [("INSERT", "new"), ("DELETE", "old"), ("UPDATE", "old"), ("UPDATE", "new")]:
        db.execute(f"""CREATE TRIGGER mark_claim_{event}_{ref} AFTER {event} ON claims
                    BEGIN INSERT OR IGNORE INTO changed_claims VALUES ({ref}.id); END""")
    db.execute("INSERT INTO claims VALUES ('Old', ?)", (json.dumps(dict(agent="red", paths=["ship/fin"])),))
    db.commit()


class Upgrade(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name) / "existing.db"
        self.db = sqlite3.connect(self.path)
        self.addCleanup(self.db.close)
        old_board(self.db)

    def test_failed_release_rolls_back_migration_and_dirty_rows(self):
        before = list(self.db.iterdump())
        with self.assertRaisesRegex(ValueError, "belongs to red"):
            with ledger.transaction(self.path) as writer:
                ledger.release(writer, "Old", "wrong")
        self.assertEqual(list(self.db.iterdump()), before)
        with ledger.transaction(self.path) as writer:
            self.assertEqual(ledger.conflicts(writer, dict(id="Q", paths=["deck", "ship"])),
                             ["Keep", "Old"])
        with self.assertRaisesRegex(ValueError, "generation"):
            with ledger.transaction(self.path) as writer:
                ledger.release(writer, "Old", "red", generation="prior")
        with ledger.transaction(self.path) as writer:
            ledger.release(writer, "Old", "red")
        self.assertEqual(claims.read_claims(self.path), {"Keep": dict(agent="green", paths=["deck"])})

    def test_old_client_repeated_writes_and_renames(self):
        active = claims.read_claims(self.path)
        self.db.execute("PRAGMA user_version=3")
        with ledger.transaction(self.path):
            pass
        schema = self.db.execute("PRAGMA schema_version").fetchone()
        self.assertEqual(claims.read_claims(self.path), active)
        with self.db:
            for _ in range(2):
                self.db.execute("UPDATE OR ABORT claims SET data=data WHERE id='Old'")
            self.db.execute("UPDATE OR ABORT claims SET id='Next' WHERE id='Old'")
            self.db.execute("DELETE FROM claims WHERE id='Next'")
            data = json.dumps(dict(agent="red", paths=["moved/fin"]))
            self.db.execute("INSERT OR ABORT INTO claims VALUES ('Next', ?)", (data,))
        dirty = set(self.db.execute("SELECT id FROM changed_claims"))
        self.assertEqual(dirty, {("Old",), ("Next",)})
        with ledger.transaction(self.path) as writer:
            self.assertEqual(ledger.conflicts(writer, dict(id="Q", paths=["ship"])), [])
            self.assertEqual(ledger.conflicts(writer, dict(id="Q", paths=["moved"])), ["Next"])
        self.assertEqual(claims.read_claims(self.path)["Keep"], active["Keep"])
        self.assertEqual(self.db.execute("PRAGMA schema_version").fetchone(), schema)
        self.assertEqual(self.db.execute("PRAGMA user_version").fetchone(), (3,))

    @unittest.skipIf(sqlite3.sqlite_version_info < (3, 24), "SQLite predates UPSERT")
    def test_upsert_against_both_new_and_upgraded_boards(self):
        for path in (self.path, self.path.with_name("empty.db")):
            with self.subTest(board=path.name), closing(sqlite3.connect(path)) as old:
                with ledger.transaction(path):
                    pass
                with old:
                    for part in ("ship/first", "ship/second", "pad"):
                        old.execute("""INSERT INTO claims VALUES ('Old', ?)
                                    ON CONFLICT(id) DO UPDATE SET data=excluded.data""",
                                    (json.dumps(dict(agent="red", paths=[part])),))
                with ledger.transaction(path) as writer:
                    self.assertEqual(ledger.conflicts(writer, dict(id="Q", paths=["ship"])), [])
                    self.assertEqual(ledger.conflicts(writer, dict(id="Q", paths=["pad"])), ["Old"])


if __name__ == "__main__":
    unittest.main()
