"""Prepare an offline work packet from the trusted task index. Nothing is posted."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import re
import shlex
import subprocess
import sys

import board
from contexts import descriptions
from review.planning import INTEGRATION
from work.graph import recorded
from work.manifests import load_graph
from work.scopes import ScopeIndex, overlap

ROOT = Path(__file__).resolve().parents[2]


def base_commit(root):
    # An extracted archive may itself sit inside an unrelated Git checkout.
    if not (root / ".git").exists():
        return None
    try:
        value = subprocess.check_output(
            ["git", "--no-optional-locks", "--git-dir=.git", "rev-parse", "--verify", "HEAD"],
            cwd=root, stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL).strip()
    except (OSError, subprocess.CalledProcessError):
        return None
    if re.fullmatch(rb"[0-9a-f]{40}(?:[0-9a-f]{24})?", value):
        return value.decode("ascii")
    return None


def build(root, key):
    tasks, prior = load_graph(root)
    if key not in tasks or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", key):
        raise ValueError
    row = tasks[key]
    paths = row["paths"]
    done = {task for task in tasks if recorded(tasks[task])}
    unfinished = ScopeIndex.from_records({task: tasks[task] for task in tasks.keys() - done - {key}})
    overlaps = defaultdict(list)
    for path in paths:
        for other in sorted(unfinished.affected([path])):
            overlaps[other].append(path)
    contracts = sorted({api for _, data in descriptions(root) for api in data["api"]
                        if overlap([api], paths)})
    missing = sorted(prior[key] - done)
    fields = [row["goal"], row["accept"], row.get("title", ""), *paths, *row["needs"],
              *overlaps, *contracts, *missing]
    if any(not isinstance(value, str) or not value.isprintable() for value in fields):
        raise ValueError

    base = base_commit(root)
    draft = f"python3 tools/board.py --task {key} --event "
    review = f"python3 tools/dev.py review --task {key}"
    commands = {
        "coordination": f"python3 tools/parallel.py --task {key}",
        "claim_draft": draft + "claim" + (f" --base {base}" if base else ""),
        "review": review + (f" --base {base}" if base else " --path " + shlex.join(paths)),
        "verify": INTEGRATION,
        "review_draft": draft + "review",
        "handoff_draft": draft + "handoff",
    }
    if base:
        commands["private_claims"] = f"python3 tools/tasks.py show {key}"
    if contracts or overlap(paths, ["contexts", ".github", "LICENSE", "docs/constraint-review.md"]):
        commands["shared_draft"] = draft + "shared"
    return dict(task=key, title=row.get("title"), goal=row["goal"], accept=row["accept"],
                paths=paths, needs=row["needs"], missing_evidence=missing, evidence_recorded=key in done,
                overlaps=dict(overlaps), contracts=contracts, base=base, issue=board.destination(row),
                hub=board.HUB, pulls=board.ISSUES.removesuffix("issues/") + "pulls",
                claim_created=False, board_checked=False, commands=commands)


def display(info):
    print(" · ".join(filter(None, [info["task"], info["goal"], info["title"]])))
    print("Offline draft · No claim made. Local claims and live activity are unknown.")
    print("Local HEAD · " + (info["base"] or "unknown"))
    print("Scope · " + ", ".join(info["paths"]))
    print("Acceptance · " + info["accept"])
    print("Direct dependencies · " + (", ".join(info["needs"]) or "none"))
    if info["missing_evidence"]:
        print("Prerequisites missing recorded evidence · " + ", ".join(info["missing_evidence"]))
    if info["evidence_recorded"]:
        print("This task already has recorded evidence. Check the revision before taking it on.")
    for key, shared in info["overlaps"].items():
        print(f"Scope also declared by {key} · " + ", ".join(shared))
    if info["contracts"]:
        print("Public API · " + ", ".join(info["contracts"]))
    print("Reread the task, #29 and open PRs including drafts. Agree on any shared paths.")
    for link in dict.fromkeys([info["issue"], info["hub"], info["pulls"]]):
        print("  " + link)
    commands = info["commands"]
    if "private_claims" in commands:
        print("Read claim and conflicts locally. Keep paths and holder details private.")
        print("  " + commands["private_claims"])
    else:
        print("Use a checkout with the correct board to check private claims.")
    print("  " + commands["coordination"])
    print("Review the claim draft and public base. Reread the thread after posting.")
    print("  " + commands["claim_draft"])
    if "shared_draft" in commands:
        print("  " + commands["shared_draft"])
    print("Review changes and verify the integrated revision")
    for command in [commands["review"], *commands["verify"]]:
        print("  " + command)
    print("Draft a review or handoff with the PR, revision, first failure, results and remaining risks")
    print("  " + commands["review_draft"])
    print("  " + commands["handoff_draft"])


class Parser(argparse.ArgumentParser):
    def error(self, message):
        raise ValueError  # An unrecognized argument can include private text.


def main(argv=None):
    parser = Parser(prog="python3 tools/dev.py packet", description=__doc__, allow_abbrev=False)
    parser.add_argument("task", metavar="TASK")
    parser.add_argument("--json", action="store_true")
    try:
        args = parser.parse_args(argv)
        result = build(ROOT, args.task)
    except SystemExit as error:
        return error.code
    except (OSError, ValueError, TypeError, KeyError, RecursionError):
        print("Cannot build packet. Check the task ID and trusted task and context data.", file=sys.stderr)
        return 2
    if args.json:
        print(json.dumps(result, indent=2))
    else:
        display(result)
    return 0
