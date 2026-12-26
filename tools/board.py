"""Print task links or prepare a public update for a person to review. Never posts."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import re
import sys

from pulls import notice_lines, marker_lines
from work.graph import recorded
from work.manifests import load_graph

ISSUES = "https://github.com/NightTrek/open-space-program/issues/"
API = "https://api.github.com/repos/NightTrek/open-space-program/issues/"
HUB = ISSUES + "29"
EVENTS = {
    "claim": "First check • <observed failure or invariant>\nShared files • <agreement or dependency>",
    "progress": "Result • <first divergence and change>\nNext • <next check>",
    "blocked": "Blocker • <reproduction and help needed>\nWork still available • <paths>",
    "shared": "Decision requested • <contract and affected teams>\nExample • <small input and expected output>",
    "review": "Review requested • <behavior, risk, and proposed constraints>\nEvidence • <commands and links>",
    "handoff": "Last verified • <revision and commands>\nNext • <remaining risk, exact step and files>",
    "release": "Released • <paths and remaining work>\nHandoff • <revision or public link>",
    "complete": "Merged • <commit and PR>\nEvidence • <full headless and rendered checks, self-test and limits>",
}


def destination(row):
    issue = row.get("issue")
    if issue is None:
        return HUB
    if type(issue) is not int or issue < 1:
        raise ValueError("Invalid issue in task declaration")
    return ISSUES + str(issue)


def draft(row, event, base=None, pr=None):
    """Use only the declared paths, ID and explicit public identifiers."""
    if base is not None and not re.fullmatch(r"[a-fA-F0-9]+", base):
        raise ValueError("Pass a hexadecimal commit identifier")
    if pr is not None and (type(pr) is not int or pr < 1):
        raise ValueError("Pass a positive pull request number")
    target = destination(row)
    link = f"#{pr}" if pr else "<link when available>"
    route = HUB if event == "shared" else target
    return "\n".join([
        f"Post on {route}", f"Open-Orbit-Task {row['id']}", f"Open-Orbit-Update {event}", "",
        f"{event.capitalize()} • <public working name> • base {base or '<commit>'}",
        f"Task • {target} • PR {link}",
        "Scope • " + ", ".join(f"`{p}`" for p in row["paths"]), EVENTS[event],
    ])


def comments(stream):
    """Accept REST comments as single objects, compact pages or paginated JSON lines."""
    for line in stream:
        if not line.strip():
            continue
        pending = [json.loads(line)]
        while pending:
            row = pending.pop()
            if isinstance(row, list):
                pending.extend(reversed(row))
                continue
            if (not isinstance(row, dict) or type(row.get("id")) is not int or row["id"] < 1
                    or not isinstance(row.get("issue_url"), str) or not isinstance(row.get("body"), str)):
                raise ValueError("Invalid comment record")
            yield row["id"], row["issue_url"], row["body"]


def _notice(body):
    events = {line.removeprefix("Open-Orbit-Update ").strip() for line in notice_lines(body)
              if line.startswith("Open-Orbit-Update ")}
    if len(events) == 1 and events <= EVENTS.keys():
        return next(iter(events)), set(marker_lines(body))
    return None, ()


def _attach(result, stream):
    destinations = defaultdict(set)
    for key, row in result.items():
        if row["url"]:
            destinations[API + row["url"].removeprefix(ISSUES)].add(key)
    hub = API + "29"
    seen, latest, notices = set(), {}, {}
    for number, address, body in comments(stream):
        if address != hub and address not in destinations or number in seen:
            continue
        seen.add(number)
        url = ISSUES + address.removeprefix(API) + f"#issuecomment-{number}"
        for key in destinations.get(address, ()):
            if number > latest.get(key, 0):
                result[key]["last_comment"] = url
                latest[key] = number
        event, keys = _notice(body)
        for key in keys:
            if key not in result or (address != hub and key not in destinations[address]):
                continue
            if number > notices.get(key, 0):
                result[key]["last_notice"] = {"event": event, "url": url}
                notices[key] = number
    return len(seen)


def activity(tasks, stream):
    """Include explicit notices for unlinked tasks without fanning out unrelated hub posts."""
    selected = {key: {"url": destination(row) if "issue" in row else None,
                      "last_comment": None, "last_notice": None}
                for key, row in tasks.items()}
    _attach(selected, stream)
    return selected


def index(tasks, *, task=None, milestone=None, stream=None):
    if task is not None and task not in tasks:
        raise ValueError("Unknown task")
    selected = {}
    for key in sorted(tasks):
        if task is not None and key != task or milestone and not key.startswith(milestone + "-"):
            continue
        row = tasks[key]
        if "issue" not in row and not (task or milestone):
            continue
        selected[key] = dict(url=destination(row), title=row.get("title", key),
                             evidence_recorded=recorded(row), last_comment=None, last_notice=None)
    count = _attach(selected, stream) if stream is not None else None
    return {"board": HUB, "comments": count, "tasks": selected}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subset = parser.add_mutually_exclusive_group()
    subset.add_argument("--task", help="Task ID")
    subset.add_argument("--milestone", help="Local milestone ID, for example M50")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--event", choices=EVENTS, help="Prepare a draft for --task")
    mode.add_argument("--comments", metavar="-", choices=["-"], help="Read optional public comment JSON from stdin")
    parser.add_argument("--base", help="Public commit ID for a draft")
    parser.add_argument("--pr", help="Public PR number for a draft")
    args = parser.parse_args()
    try:
        tasks, _ = load_graph(Path(__file__).resolve().parents[1])
        if args.event:
            if args.task not in tasks:
                parser.error("Choose a known --task to draft an update.")
            pr = int(args.pr) if args.pr is not None else None
            print(draft(tasks[args.task], args.event, args.base, pr))
        else:
            if args.pr or args.base:
                parser.error("--base and --pr apply only to --event.")
            result = index(tasks, task=args.task, milestone=args.milestone,
                           stream=sys.stdin if args.comments else None)
            print(json.dumps(result, indent=2, ensure_ascii=False))
    except (OSError, KeyError, TypeError, ValueError, RecursionError):
        parser.exit(1, "Cannot prepare board output. Check task ID, commit, PR number and JSON input.\n")


if __name__ == "__main__":
    main()
