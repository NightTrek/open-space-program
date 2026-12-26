"""Indexed claim storage. Writers hold one SQLite transaction over check and insert."""
from contextlib import closing, contextmanager
import json
import sqlite3
from uuid import uuid4

from work.scopes import components


def _prefixes(paths):
    for raw in paths:
        parts = components(raw)
        for count in range(1, len(parts) + 1):
            yield "/".join(parts[:count]), count == len(parts)


def _prepare(db):
    # All four triggers are installed together under BEGIN IMMEDIATE. Use a
    # versioned trigger name so existing indexed boards upgrade just once.
    if db.execute("""SELECT 1 FROM sqlite_master WHERE type='trigger'
                     AND name='mark_claim_INSERT_new_once'""").fetchone():
        return
    if not db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='claim_paths'").fetchone():
        db.execute("CREATE TABLE IF NOT EXISTS claims (id TEXT PRIMARY KEY, data TEXT NOT NULL)")
        db.execute("CREATE TABLE claim_paths (id TEXT, path TEXT, leaf INTEGER, PRIMARY KEY (id, path, leaf))")
        db.execute("CREATE INDEX by_scope ON claim_paths (path, leaf, id)")
        db.execute("CREATE TABLE changed_claims (id TEXT PRIMARY KEY)")
        db.execute("INSERT INTO changed_claims SELECT id FROM claims")

    # An outer OR ABORT or UPSERT may override INSERT OR IGNORE inside a
    # trigger. Test membership before inserting, even across repeated edits.
    for event, ref in [("INSERT", "new"), ("DELETE", "old"), ("UPDATE", "old"), ("UPDATE", "new")]:
        name = f"mark_claim_{event}_{ref}"
        db.execute(f"DROP TRIGGER IF EXISTS {name}")
        db.execute(f"""CREATE TRIGGER {name}_once AFTER {event} ON claims
                    WHEN NOT EXISTS (SELECT 1 FROM changed_claims WHERE id = {ref}.id)
                    BEGIN
                        INSERT INTO changed_claims VALUES ({ref}.id);
                    END""")


def _refresh(db):
    """Refresh only dirty claim ids, using the paths at the time of the claim."""
    pending = db.execute("""SELECT changed_claims.id, claims.data FROM changed_claims
                            LEFT JOIN claims USING (id)""").fetchall()
    for key, data in pending:
        db.execute("DELETE FROM claim_paths WHERE id = ?", (key,))
        if data is not None:
            rows = ((key, scope, leaf) for scope, leaf in _prefixes(json.loads(data)["paths"]))
            db.executemany("INSERT OR IGNORE INTO claim_paths VALUES (?, ?, ?)", rows)
    if pending:
        db.execute("DELETE FROM changed_claims")


def conflicts(db, claim):
    """Only a terminal match on a proper prefix is a collision.

    A request for 'ship' also covers 'ship/wing'. A request for 'ship/engine'
    shares the first component with that wing but has a different leaf.
    """
    holders = {row[0] for row in db.execute("SELECT id FROM claims WHERE id = ?", (claim["id"],))}
    for path, leaf in set(_prefixes(claim["paths"])):
        query = "SELECT id FROM claim_paths WHERE path = ?"
        if not leaf:
            query += " AND leaf = 1"
        holders.update(row[0] for row in db.execute(query, (path,)))
    return sorted(holders)


def _record(db, key):
    row = db.execute("SELECT data FROM claims WHERE id = ?", (key,)).fetchone()
    if row is None:
        raise ValueError(f"No local claim for {key}")
    return json.loads(row[0])


@contextmanager
def transaction(path):
    with closing(sqlite3.connect(path)) as db, db:
        db.execute("BEGIN IMMEDIATE")
        _prepare(db)
        _refresh(db)
        yield db


def acquire(db, claim, *, guarded=False):
    held = conflicts(db, claim)
    if held:
        details = ", ".join(f"{key} ({_record(db, key)['agent']})" for key in held)
        raise ValueError(f"Local claim conflict with {details}")
    if guarded or "generation" in claim:
        # Even a recycled guarded record represents a fresh acquisition.
        claim = dict(claim, generation=uuid4().hex)
    db.execute("INSERT INTO claims VALUES (?, ?)", (claim["id"], json.dumps(claim)))
    _refresh(db)
    return {"claimed": claim}


def release(db, key, agent, *, generation=None):
    row = _record(db, key)
    if row["agent"] != agent:
        raise ValueError(f"Claim for {key} belongs to {row['agent']}")
    if "generation" in row:
        if generation is None:
            raise ValueError(f"Guarded claim for {key} requires --generation from the original receipt")
        if not generation or generation != row["generation"]:
            raise ValueError(f"Claim generation mismatch for {key}")
    elif generation is not None:
        raise ValueError(f"Claim for {key} has no generation")
    db.execute("DELETE FROM claims WHERE id = ?", (key,))
    _refresh(db)
    return {"released": key}
