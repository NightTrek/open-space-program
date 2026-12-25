"""Inspect a cross-milestone task graph and coordinate optional worktree claims."""
import argparse
from contextlib import closing
from datetime import datetime, timezone
import json
from pathlib import Path, PurePosixPath
import shutil
import sqlite3
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def overlap(left, right):
    """Compare complete path components, including nested directory scopes."""
    for x in map(PurePosixPath, left):
        for y in map(PurePosixPath, right):
            if x == y or x in y.parents or y in x.parents:
                return x, y
    return None


def validate(tasks, goals):
    by_id = {t["id"]: t for t in tasks}
    if len(by_id) != len(tasks) or not tasks:
        raise ValueError("empty or duplicate task list")
    prior = {}

    def visit(key, stack):
        if key in stack or key not in by_id:
            raise ValueError(f"cycle or missing dependency: {stack + [key]}")
        if key not in prior:
            parents = by_id[key]["needs"]
            prior[key] = set(parents).union(*(visit(p, stack + [key]) for p in parents))
        return prior[key]

    for key, task in by_id.items():
        visit(key, [])
        if task["goal"] not in goals or not task["accept"].strip() or not task["paths"]:
            raise ValueError(f"{key}: missing requirement, evidence or scope")
        for raw in task["paths"]:
            p = PurePosixPath(raw)
            if p.is_absolute() or ".." in p.parts or not p.parts or "\\" in raw:
                raise ValueError(f"{key}: invalid scope {raw}")
    for a in by_id:
        for b in by_id:
            if a >= b or a in prior[b] or b in prior[a]:
                continue
            clash = overlap(by_id[a]["paths"], by_id[b]["paths"])
            if clash:
                raise ValueError(f"overlap: {a} {clash[0]} and {b} {clash[1]}")
    return prior


def load_graph():
    records = []
    for path in sorted((ROOT / "tasks").glob("*.json")):
        records.extend(json.loads(path.read_text(encoding="utf-8")))
    goals = "\n".join(p.read_text(encoding="utf-8") for p in (ROOT / "docs").glob("*.md"))
    prior = validate(records, goals)
    return {t["id"]: t for t in records}, prior


def recorded(task):
    """Only summarize recorded evidence. Never execute commands in a manifest."""
    evidence = task.get("evidence")
    return (task.get("status") == "done" and isinstance(evidence, dict)
            and all(isinstance(evidence.get(k), str) and evidence[k].strip()
                    for k in ("revision", "command", "result")))


def conflicts(task, claims):
    # A claim may come from an older branch with different paths or task IDs.
    return sorted(key for key, claim in claims.items()
                  if key == task["id"] or overlap(task["paths"], claim["paths"]))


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
                     base=git("rev-parse", "HEAD"), worktree=str(ROOT), handoff=args.handoff,
                     claimed_at=datetime.now(timezone.utc).isoformat())

    # Serialize the *check and write* across worktrees. A process exit rolls
    # back the transaction. No branch or tracked file is touched.
    with closing(sqlite3.connect(path)) as db, db:
        db.execute("BEGIN IMMEDIATE")
        db.execute("CREATE TABLE IF NOT EXISTS claims (id TEXT PRIMARY KEY, data TEXT NOT NULL)")
        claims = read_rows(db)
        if args.command == "release":
            if key not in claims:
                raise ValueError(f"No local claim for {key}")
            if claims[key]["agent"] != agent:
                raise ValueError(f"Claim for {key} belongs to {claims[key]['agent']}")
            db.execute("DELETE FROM claims WHERE id = ?", (key,))
            return {"released": key}
        held = conflicts(task, claims)
        if held:
            details = ", ".join(f"{k} ({claims[k]['agent']})" for k in held)
            raise ValueError(f"Local claim conflict with {details}")
        db.execute("INSERT INTO claims VALUES (?, ?)", (key, json.dumps(claim)))
        return {"claimed": claim}


def parse(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command")
    for action in ("ready", "status"):
        sub = commands.add_parser(action, help=f"Print {action} across the task graph")
        sub.add_argument("--milestone", help="Limit output, e.g. M2")
    for action in ("show", "claim", "release"):
        sub = commands.add_parser(action, help=f"{action.capitalize()} one task")
        sub.add_argument("task")
        if action != "show":
            sub.add_argument("--agent", help="Local coordination label, defaults to worktree name")
        if action == "claim":
            sub.add_argument("--handoff", help="Optional handoff time or note")
    return parser.parse_args(argv or ["ready"])


def run(argv):
    tasks, prior = load_graph()
    if argv and not argv[0].startswith("-") and argv[0] not in ("ready", "status", "show", "claim", "release"):
        # Original positional form simulates an explicit list of completed IDs.
        done = set(argv)
        if done - prior.keys() or any(prior[k] - done for k in done):
            raise ValueError("Unknown or incomplete prerequisite chain")
        milestones = {k.partition("-")[0] for k in done}
        return {"ready": [k for k in tasks if k.partition("-")[0] in milestones
                          and k not in done and prior[k] <= done]}

    args = parse(argv)
    key = getattr(args, "task", None)
    if key is not None and key not in tasks and args.command != "release":
        raise ValueError(f"Unknown task {key}")
    path = store_path()
    if args.command in ("claim", "release"):
        return change_claim(path, args, tasks)

    claims = read_claims(path)
    milestone = getattr(args, "milestone", None)
    visible = [k for k in tasks if not milestone or k.partition("-")[0] == milestone]
    if not visible:
        raise ValueError(f"Unknown milestone {milestone}")
    done = {k for k in tasks if recorded(tasks[k])}
    waiting = {k: sorted(prior[k] - done) for k in visible if k not in done and prior[k] - done}
    occupied = {}
    for key_id in visible:
        peers = [other for other in conflicts(tasks[key_id], claims) if other != key_id]
        if peers:
            occupied[key_id] = peers
    ready = [k for k in visible if k not in done and k not in waiting
             and k not in occupied and k not in claims]
    if args.command == "ready":
        return {"ready": ready}
    if args.command == "show":
        state = ("done" if key in done else "claimed" if key in claims else
                 "ready" if key in ready else "waiting")
        return {**tasks[key], "status": state, "waiting_for": waiting.get(key, []),
                "claim": claims.get(key), "conflicts": occupied.get(key, [])}
    return {"ready": ready, "done": [k for k in visible if k in done], "waiting": waiting,
            "claims": claims, "conflicts": occupied,
            "notes": {k: tasks[k]["note"] for k in visible if tasks[k].get("note")},
            "missing_evidence": [k for k in visible if tasks[k].get("status") == "done" and k not in done]}


if __name__ == "__main__":
    try:
        print(json.dumps(run(sys.argv[1:]), ensure_ascii=False))
    except (ValueError, KeyError, TypeError, OSError, sqlite3.Error) as error:
        sys.exit(str(error))
