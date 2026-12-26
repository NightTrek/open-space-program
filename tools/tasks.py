"""Inspect a cross-milestone task graph and coordinate optional worktree claims."""
import argparse
import json
from pathlib import Path
import sqlite3
import sys

from work.claims import change_claim, read_claims, store_path
from work.graph import recorded, validate
from work.manifests import load_graph
from work.scopes import ScopeIndex, overlap

ROOT = Path(__file__).resolve().parents[1]


def parse(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command")
    for action in ("ready", "status"):
        sub = commands.add_parser(action, help=f"Print {action} across the task graph")
        sub.add_argument("--milestone", help="Limit output, e.g. M2")
        sub.add_argument("--path", help="Show tasks with a scope covering or inside this path")
        sub.add_argument("--goal", help="Filter by requirement, e.g. NAV-04")
        if action == "status":
            sub.add_argument("--summary", action="store_true", help="Counts without listing all ancestors")
    for action in ("show", "claim", "release"):
        sub = commands.add_parser(action, help=f"{action.capitalize()} one task")
        sub.add_argument("task")
        if action != "show":
            sub.add_argument("--agent", help="Local coordination label, defaults to worktree name")
        if action == "claim":
            sub.add_argument("--handoff", help="Optional handoff time or note")
            sub.add_argument("--guarded", action="store_true",
                             help="Require claimed.generation to release with updated clients")
        if action == "release":
            sub.add_argument("--generation",
                             help="Match the generation from the original guarded claim receipt")
    for sub in commands.choices.values():
        sub.add_argument("--board", type=Path, help="Optional common SQLite file for clones on the same host")
    return parser.parse_args(argv or ["ready"])


def run(argv):
    tasks, prior = load_graph(ROOT)
    if argv and not argv[0].startswith("-") and argv[0] not in ("ready", "status", "show", "claim", "release"):
        # Original positional form simulates an explicit list of completed IDs.
        done = set(argv)
        unblocked = prior.unblocked(done)
        if not done <= unblocked:
            raise ValueError("Unknown or incomplete prerequisite chain")
        milestones = {k.partition("-")[0] for k in done}
        return {"ready": [k for k in tasks if k.partition("-")[0] in milestones
                          and k not in done and k in unblocked]}

    args = parse(argv)
    key = getattr(args, "task", None)
    if key is not None and key not in tasks and args.command != "release":
        raise ValueError(f"Unknown task {key}")
    path = args.board.resolve() if args.board else store_path()
    if args.command in ("claim", "release"):
        return change_claim(path, args, tasks)

    claims = read_claims(path)
    milestone = getattr(args, "milestone", None)
    visible = [key] if key else [k for k in tasks if not milestone or k.partition("-")[0] == milestone]
    if not visible:
        raise ValueError(f"Unknown milestone {milestone}")
    if getattr(args, "goal", None):
        visible = [k for k in visible if tasks[k]["goal"] == args.goal]
    if getattr(args, "path", None):
        query = ScopeIndex()
        query.add("query", args.path)
        visible = [k for k in visible if query.affected(tasks[k]["paths"])]
    done = {k for k, task in tasks.items() if recorded(task)}
    unblocked = prior.unblocked(done)
    held = ScopeIndex.from_records(claims)
    occupied = {}
    if claims:
        for key_id in visible:
            peers = held.affected(tasks[key_id]["paths"]) - {key_id}
            if peers:
                occupied[key_id] = sorted(peers)
    ready = [k for k in visible if k not in done and k in unblocked
             and k not in occupied and k not in claims]
    if args.command == "ready":
        return {"ready": ready}
    blocked = [k for k in visible if k not in done and k not in unblocked]
    if getattr(args, "summary", False):
        return {"tasks": len(visible), "ready": len(ready), "done": len(done.intersection(visible)),
                "waiting": len(blocked), "claims": len(claims), "conflicts": len(occupied)}
    waiting = {k: sorted(prior[k] - done) for k in blocked}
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
