"""Refinement checks on disposable boards. Only the Git metadata source is stubbed."""
from contextlib import closing
from itertools import product
import json
from pathlib import Path
import sqlite3
import sys
from types import SimpleNamespace
from unittest.mock import patch

from model import Call, COMMANDS, components, intersects, legal_boards, rows, serial

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from work import claims, ledger, scopes


def check(ok, *detail):
    # Keep the checker active even when Python runs with -O.
    if not ok:
        raise AssertionError(detail)


def record(op):
    return dict(id=op.task, agent=op.agent, paths=list(op.paths))


def invoke(path, op, *, guarded=False, generation=None):
    args = SimpleNamespace(command="claim" if op.paths else "release",
                           agent=op.agent, task=op.task, board=path, handoff="sample",
                           guarded=guarded, generation=generation)
    task = dict(record(op), goal="trial", needs=[], accept="sample")
    # Release in a worktree where the task has been retired.
    return claims.change_claim(path, args, {op.task: task} if op.paths else {})


def audit(db, path, board):
    data = claims.read_claims(path)
    observed = frozenset(Call(row["agent"], key, tuple(row["paths"])) for key, row in data.items())
    check(observed == board, "committed records", board, observed)
    expected = {(c.task, path, leaf) for c in board for path, leaf in rows(c)}
    actual = set(db.execute("SELECT id, path, leaf FROM claim_paths"))
    check(expected == actual, "prefix rows", board, expected ^ actual)
    check(not db.execute("SELECT * FROM changed_claims").fetchall(), "dirty keys after commit")
    return data


def blocked(db):
    try:
        db.execute("BEGIN IMMEDIATE")
    except sqlite3.OperationalError as error:
        if str(error) != "database is locked":
            raise
    else:
        db.rollback()
        raise AssertionError("second writer entered the checked region")


class Abort(Exception):
    pass


def rollback_edge(db, path, before, op):
    """Probe the real writer boundary before and after the private change."""
    try:
        with ledger.transaction(path) as writer:
            blocked(db)
            if op.paths:
                ledger.acquire(writer, record(op))
            else:
                ledger.release(writer, op.task, op.agent)
            blocked(db)
            check(claims.read_claims(path) == before, "uncommitted write visible", op)
            raise Abort
    except Abort:
        pass
    check(claims.read_claims(path) == before, "rollback changed rows", op)


def edge(db, path, board, op):
    before = audit(db, path, board)
    expected, error = serial(board, op)
    if not error:
        rollback_edge(db, path, before, op)
        audit(db, path, board)
    try:
        result = invoke(path, op)
    except ValueError as exc:
        check(error and str(exc) == error, board, op, error, str(exc))
    else:
        check(not error, "unexpected grant", board, op)
    after = audit(db, path, expected)
    for key in before.keys() & after.keys():
        check(before[key] == after[key], "changed existing record", key, op)
    if error:
        return False
    if op.paths:
        row = after[op.task]
        check(result == {"claimed": row} and row["id"] == op.task and "worktree" not in row,
              "wrong receipt or local path on explicit board", op)
        undo = Call(op.agent, op.task)
    else:
        check(result == {"released": op.task}, "wrong release receipt", op)
        undo = next(c for c in board if c.task == op.task)
    invoke(path, undo)
    audit(db, path, board)
    return True


def replay(root, commands=COMMANDS):
    boards = accepted = transitions = 0
    with patch.object(claims, "git", new=lambda *args: "fixture"):
        for board in legal_boards(commands):
            path = root / f"board-{boards}.db"
            boards += 1
            with ledger.transaction(path):
                pass
            for op in sorted(board):
                invoke(path, op)
            with closing(sqlite3.connect(path, timeout=0)) as db:
                index = scopes.ScopeIndex.from_records(claims.read_claims(path))
                for op in commands:
                    if op.paths:
                        peers = {held.task for held in board if any(
                            intersects(x, y) for x in held.paths for y in op.paths)}
                        check(index.affected(op.paths) == peers, "trie", board, op)
                    accepted += edge(db, path, board, op)
                    transitions += 1
    return dict(boards=boards, transitions=transitions, commits=accepted,
                rejected=transitions - accepted, rollbacks=accepted, lock_probes=2 * accepted)


def scope_matrix(path):
    names = ["/".join(t) for n in (1, 2, 3) for t in product(("a", "air", "π"), repeat=n)]
    names.extend(("./a///air/.", "π/", "a/*.gd", "a/test.gd", "a A", "A"))
    bad = ("", ".", "./", "/", "//a", "/a", "../a", "a/../b", "a/..", "a\\b")
    for raw in bad:
        for reader in (components, scopes.components):
            try:
                reader(raw)
            except ValueError:
                continue
            raise AssertionError(("accepted malformed scope", raw))
    with ledger.transaction(path) as db:
        for left in names:
            check(components(left) == scopes.components(left), "normalization", left)
            owner = Call("blue", "A", (left,))
            index = scopes.ScopeIndex()
            index.add("A", left)
            ledger.acquire(db, record(owner))
            for right in names:
                wanted = intersects(left, right)
                query = record(Call("red", "B", (right,)))
                check(ledger.conflicts(db, query) == (["A"] if wanted else []), "SQL", left, right)
                check(index.affected([right]) == ({"A"} if wanted else set()), "trie", left, right)
                check(bool(scopes.overlap([left], [right])) == wanted, "diagnostic", left, right)
            ledger.release(db, "A", "blue")
    return dict(names=len(names), ordered_pairs=len(names)**2, malformed=len(bad))


def legacy(path):
    """A prior writer knows only the claims table. Recheck dirty rows on entry."""
    old = Call("blue", "Old", ("ship/fin",))
    moved = Call("red", "Moved", ("shipyard",))
    with closing(sqlite3.connect(path)) as db:
        with db:
            db.execute("CREATE TABLE claims (id TEXT PRIMARY KEY, data TEXT NOT NULL)")
            db.execute("INSERT INTO claims VALUES (?, ?)", (old.task, json.dumps(record(old))))
        # A conflicting first writer aborts the DDL. Old data must still be
        # readable and must not disappear from the next successful migration.
        try:
            with ledger.transaction(path) as writer:
                ledger.acquire(writer, record(Call("blue", "Q", ("ship",))))
        except ValueError as exc:
            check("Old" in str(exc), "missing legacy holder", exc)
        else:
            raise AssertionError("missed conflict during migration")
        check(claims.read_claims(path) == {"Old": record(old)}, "aborted migration")
        with ledger.transaction(path):
            pass
        audit(db, path, {old})
        changes = (
            ("UPDATE claims SET id=?, data=?", moved),
            ("DELETE FROM claims", None),
            ("INSERT INTO claims VALUES (?, ?)", old),
            ("INSERT OR REPLACE INTO claims VALUES (?, ?)", Call("red", "Old", ("dock",))),
        )
        for sql, op in changes:
            with db:
                db.execute(sql, (op.task, json.dumps(record(op))) if op else ())
            with ledger.transaction(path):
                pass
            audit(db, path, {op} if op else set())
    return dict(aborted_migration=1, initial_migration=1, dirty_changes=len(changes))


def guarded_replays(root):
    """Retry the original successful release against a different acquisition."""
    acquire = Call("blue", "Port", ("ship/port",))
    release = Call("blue", "Port")
    modes = [(False, True), (True, False), (True, True)]
    with patch.object(claims, "git", new=lambda *args: "fixture"):
        for i, (old, new) in enumerate(modes):
            path = root / f"guard-{i}.db"
            first = invoke(path, acquire, guarded=old)["claimed"]
            check(bool(first.get("generation")) == old, "wrong initial mode", i)
            token = first.get("generation")
            invoke(path, release, generation=token)
            second = invoke(path, acquire, guarded=new)["claimed"]
            check(bool(second.get("generation")) == new, "wrong reissue mode", i)
            try:
                invoke(path, release, generation=token)
            except ValueError as exc:
                check("generation" in str(exc), "unexpected refusal", exc)
            else:
                raise AssertionError(("stale release accepted", old, new))
            check(claims.read_claims(path) == {"Port": second}, "reissue changed", i)
            invoke(path, release, generation=second.get("generation"))
            check(not claims.read_claims(path), "valid release failed", i)
    return dict(stale_retries_refused=len(modes), valid_releases=2 * len(modes))


def witnesses(root):
    """Observations outside the exclusion theorem. A future fix may change these."""
    path = root / "reuse.db"
    first = Call("blue", "Port", ("ship/port",))
    retry = Call("blue", "Port")
    second = Call("blue", "Port", ("shipyard",))
    sequence = (first, retry, second, retry)
    with patch.object(claims, "git", new=lambda *args: "fixture"):
        for call in sequence[:3]:
            invoke(path, call)
        check(claims.read_claims(path)["Port"]["paths"] == ["shipyard"], "expected reissue")
        try:
            invoke(path, retry)
        except ValueError:
            pass
    reuse = {"trace": [c.describe() for c in sequence],
             "delayed_release_cleared_reissue": "Port" not in claims.read_claims(path)}
    path = root / "prior.db"
    with ledger.transaction(path) as writer:
        ledger.acquire(writer, record(first))
    failures = []
    with closing(sqlite3.connect(path)) as db:
        statements = ["UPDATE OR ABORT claims SET data=data"]
        if sqlite3.sqlite_version_info >= (3, 24):
            statements.append("INSERT INTO claims SELECT * FROM claims WHERE 1 "
                              "ON CONFLICT(id) DO UPDATE SET data=excluded.data")
        for sql in statements:
            try:
                with db:
                    db.execute(sql)
            except sqlite3.IntegrityError as exc:
                failures.append(dict(statement=sql, error=str(exc)))
            with ledger.transaction(path):
                pass
            audit(db, path, {first})
    return dict(label_reuse=reuse, attempted_legacy_writes=len(statements),
                legacy_write_errors=failures)
