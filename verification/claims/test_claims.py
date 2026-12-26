"""Small regressions. Use check.py for the full state graph and database replay."""
from contextlib import closing, contextmanager
from itertools import product
from pathlib import Path
import sqlite3
import tempfile
import unittest
from unittest.mock import patch

from model import Call, COMMANDS, Counterexample, components, conflict, explore, indexed, serial
from sqlite_board import ledger, legacy, replay, rollback_edge


class ClaimTests(unittest.TestCase):
    def test_components_and_terminal_pairs(self):
        self.assertEqual(components("./ship///panel/."), ("ship", "panel"))
        for raw in ("", ".", "/a", "../root", "ship/../root", "ship\\fin"):
            with self.assertRaises(ValueError):
                components(raw)
        for a, b in product((x for x in COMMANDS if x.paths), repeat=2):
            self.assertEqual(conflict(a, b), indexed(a, b), (a, b))

    def test_reissued_id_and_different_labels(self):
        old = Call("blue", "Port", ("ship/port",))
        records = frozenset([old])
        self.assertEqual(serial(records, Call("red", "Port"))[0], records)
        self.assertEqual(serial(records, Call("red", "Port", ("shipyard",)))[0], records)
        self.assertEqual(serial(records, Call("blue", "Port")), (frozenset(), ""))

    def test_atomic_and_split_checks(self):
        commands = [Call("blue", "Hull", ("ship",)), Call("red", "Port", ("ship/port",))]
        ok = explore(commands)
        self.assertEqual(ok["boards"], 3)
        self.assertGreater(ok["blocked"], 0)
        self.assertGreater(ok["rollbacks"], 0)
        with self.assertRaises(Counterexample) as caught:
            explore(commands, split=True)
        self.assertIn("overlap", str(caught.exception))
        self.assertEqual(len(caught.exception.trace), 8)

    def test_siblings_can_publish(self):
        commands = [Call("blue", "A", ("ship/a",)), Call("red", "B", ("ship/b",))]
        self.assertEqual(explore(commands)["boards"], 4)

    def test_detects_omitted_ancestor_check(self):
        actual = ledger.conflicts

        def missing(db, claim):
            return [] if claim["id"] == "Port" else actual(db, claim)

        commands = [Call("blue", "Hull", ("ship",)), Call("red", "Port", ("ship/port",))]
        with tempfile.TemporaryDirectory() as tmp, patch.object(ledger, "conflicts", new=missing):
            with self.assertRaisesRegex(AssertionError, "unexpected grant"):
                replay(Path(tmp), commands)

    def test_detects_late_writer_lock(self):
        @contextmanager
        def deferred(path):
            with closing(sqlite3.connect(path)) as db, db:
                db.execute("BEGIN DEFERRED")
                yield db

        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "trial.db"
            with ledger.transaction(path):
                pass
            with closing(sqlite3.connect(path, timeout=0)) as db:
                with patch.object(ledger, "transaction", new=deferred):
                    with self.assertRaisesRegex(AssertionError, "second writer entered"):
                        rollback_edge(db, path, {}, Call("blue", "Hull", ("ship",)))

    def test_real_sqlite(self):
        with tempfile.TemporaryDirectory() as tmp:
            commands = [Call(agent, key, paths) for agent in ("blue", "red")
                        for key, raw in (("Hull", "ship"), ("Port", "ship/port"))
                        for paths in ((raw,), ())]
            result = replay(Path(tmp), commands)
            self.assertEqual(result["boards"], 5)
            self.assertEqual(result["transitions"], 40)
            self.assertGreater(result["rollbacks"], 0)
            legacy(Path(tmp) / "legacy.sqlite3")


if __name__ == "__main__":
    unittest.main()
