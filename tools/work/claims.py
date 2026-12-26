"""Coordinate optional local claims through one SQLite transaction per change."""
from contextlib import closing
from datetime import datetime, timezone
import json
from pathlib import Path
import shutil
import sqlite3
import subprocess

from work import ledger

ROOT = Path(__file__).resolve().parents[2]


def git(*args):
    result = subprocess.run(["git", "-C", ROOT, *args], text=True, capture_output=True)
    if result.returncode:
        raise ValueError(result.stderr.strip() or "Git metadata unavailable")
    return result.stdout.strip()


def store_path():
    if not (ROOT / ".git").exists() or not shutil.which("git"):
        return None
    return (ROOT / git("rev-parse", "--git-common-dir")).resolve() / "osp-claims.sqlite3"


def read_rows(db):
    return {key: json.loads(data) for key, data in
            db.execute("SELECT id, data FROM claims ORDER BY id")}


def read_claims(path):
    if path is None or not path.exists():
        return {}
    with closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)) as db:
        # A concurrent first writer may still be creating the table.
        if not db.execute("SELECT 1 FROM sqlite_master WHERE name='claims'").fetchone():
            return {}
        return read_rows(db)


def change_claim(path, args, tasks):
    if path is None:
        raise ValueError("Local claims need a Git worktree. Ready, status and show also work in archives.")
    agent = args.agent or ROOT.name
    key = args.task
    if args.command == "claim":
        task = tasks[key]
        claim = {k: task[k] for k in ("id", "goal", "needs", "paths", "accept")}
        claim.update(agent=agent, branch=git("rev-parse", "--abbrev-ref", "HEAD"),
                     base=git("rev-parse", "HEAD"), handoff=args.handoff,
                     claimed_at=datetime.now(timezone.utc).isoformat())
        if not args.board:
            claim["worktree"] = str(ROOT)

    with ledger.transaction(path) as db:
        if args.command == "release":
            return ledger.release(db, key, agent, generation=getattr(args, "generation", None))
        return ledger.acquire(db, claim, guarded=getattr(args, "guarded", False))
