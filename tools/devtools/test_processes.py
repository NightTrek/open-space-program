"""Race independent local writers on a disposable board without Git or a live claim."""
from concurrent.futures import ProcessPoolExecutor, as_completed
import multiprocessing
from pathlib import Path
import sqlite3
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from work import claims, ledger


def start_worker(gate):
    global rendezvous
    rendezvous = gate


def request(board, action, row):
    rendezvous.wait()  # Each of the four requests must have its own process.
    key = row["id"]
    try:
        with ledger.transaction(board) as db:
            if action in ("release", "reissue"):
                ledger.release(db, key, row["agent"], generation=row["generation"])
                if action == "release":
                    return "released"
            ledger.acquire(db, row, guarded=True)
            return "claimed"
    except ValueError as error:
        if str(error).startswith("Local claim conflict with "):
            return "conflict"
        if str(error) == f"Claim generation mismatch for {key}":
            return "stale"
        if str(error) == f"No local claim for {key}":
            return "absent"
        return "unexpected claim denial"
    except sqlite3.Error as error:
        # Never count a busy writer or an I/O failure as an expected denial.
        return getattr(error, "sqlite_errorname", type(error).__name__)


class ProcessTests(unittest.TestCase):
    def test_contested_scope_and_guarded_handoff(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        board = Path(work.name) / "claims.db"
        context = multiprocessing.get_context("spawn")
        gate = context.Barrier(4)
        pool = ProcessPoolExecutor(4, mp_context=context, initializer=start_worker, initargs=(gate,))
        self.addCleanup(pool.shutdown)
        self.addCleanup(gate.abort)  # Free waiting peers before joining workers on failure.

        def wave(jobs):
            self.assertEqual(len(jobs), 4)
            pending = [pool.submit(request, board, *job) for job in jobs]
            results = {job: job.result() for job in as_completed(pending)}
            return [results[job] for job in pending]

        tasks = [dict(id=str(i), agent="shared", paths=[scope])
                 for i, scope in enumerate(("ship", "ship/wing", "dock/front", "dock/rear"))]
        outcomes = wave([("claim", row) for row in tasks])
        self.assertCountEqual(outcomes[:2], ["claimed", "conflict"])
        self.assertEqual(outcomes[2:], ["claimed", "claimed"])
        winner = outcomes.index("claimed")
        contender = ("claim", tasks[1 - winner])
        original = claims.read_claims(board)
        self.assertEqual(set(original), {str(winner), "2", "3"})

        # Replace each holder under the same label while the rival retries.
        self.assertEqual(wave([("reissue", row) for row in original.values()] + [contender]),
                         ["claimed"] * 3 + ["conflict"])
        current = claims.read_claims(board)
        self.assertEqual(set(current), set(original))
        generations = {row["generation"] for rows in (original, current) for row in rows.values()}
        self.assertEqual(len(generations), 6)
        self.assertTrue(all(generations))
        for key in original:
            for record in (original[key], current[key]):
                self.assertTrue(record == dict(tasks[int(key)], generation=record["generation"]),
                                "Guarded handoff changed the agent or scope")
        self.assertEqual(wave([("release", row) for row in original.values()] + [contender]),
                         ["stale"] * 3 + ["conflict"])
        self.assertTrue(claims.read_claims(board) == current, "A stale release changed the board")

        # A late duplicate can arrive before or after its replacement releases.
        late = ("release", original[str(winner)])
        outcomes = wave([("release", row) for row in current.values()] + [late])
        self.assertEqual(outcomes[:3], ["released"] * 3)
        self.assertIn(outcomes[3], ("stale", "absent"))
        self.assertFalse(bool(claims.read_claims(board)), "Current releases left a holder")


if __name__ == "__main__":
    unittest.main()
