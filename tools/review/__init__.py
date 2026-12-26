"""Plan a review offline from a trusted checkout. No checks run."""
import json
from pathlib import Path
import sys

from devtools.options import Once, Parser, UsageError
from .changes import ReviewError
from .planning import plan

ROOT = Path(__file__).resolve().parents[2]


def parse(argv):
    parser = Parser(prog="python3 tools/dev.py review", description=__doc__, allow_abbrev=False)
    parser.add_argument("--base", action=Once, help="local base commit, default HEAD for the working tree")
    parser.add_argument("--head", action=Once, help="compare from the merge base to this local commit")
    parser.add_argument("--exact", action="store_true", help="compare --base directly to --head")
    parser.add_argument("--path", action="extend", nargs="+", metavar="PATH",
                        help="plan for repository paths instead of Git changes, repeatable")
    parser.add_argument("--task", action=Once, help="flag paths outside this task's declared scope")
    parser.add_argument("--json", action="store_true", help="include all paths and affected suites")
    args = parser.parse_args(argv)
    if args.path and (args.base is not None or args.head is not None):
        raise ReviewError("Choose --path or a Git comparison.")
    if args.base == "" or args.head == "":
        raise ReviewError("Supply a local revision for each Git option.")
    if args.head is not None and not args.base:
        raise ReviewError("Use --base with --head.")
    if args.exact and not args.head:
        raise ReviewError("Use --exact with --base and --head.")
    return args


def display(report):
    comparison = report["comparison"]
    kind = comparison["kind"]
    if kind == "worktree":
        subject = f"{comparison['base'][:12]} to index, working tree and untracked files"
    elif kind == "paths":
        subject = "explicit paths"
    else:
        start = comparison.get("merge_base", comparison["base"])
        subject = f"{kind} · {start[:12]} to {comparison['head'][:12]}"
    print(f"Review plan · {subject} · No checks run")
    if not report["paths"] and not report["gaps"]:
        print("No changes to review.")
        return

    def show(label, values):
        if values:
            print(label + " · " + ", ".join(values))

    impact = report["impact"]
    print(f"Paths {len(report['paths'])} · Downstream contexts {len(impact['downstream'])} · "
          f"Related suites {len(impact['suites'])} · --json for details")
    show("Owners", impact["direct"])
    show("Public API", report["contracts"])
    for row in report["changes"]:
        if row["status"] == "R":
            print(f"Moved · {row['previous']} → {row['path']}")
        elif row["status"] == "D":
            print(f"Deleted · {row['path']}")
    show("Unmapped", impact["unassigned"])
    if report["overlaps"]:
        print(f"Paths shared by task records · {len(report['overlaps'])} · check coordination")
    if report["task"]:
        show("Outside " + report["task"], report["outside_task"])
    requirements = {}
    for key, task in report["tasks"].items():
        if not report["task"] or report["task"] == key:
            requirements.setdefault((task["goal"], task["requirement"]), []).append(key)
    for (goal, link), ids in requirements.items():
        show(f"{goal} · {link or 'check requirement location'}", ids)
    for item in report["risks"] + report["gaps"]:
        print("Check · " + item)
    for group, label in [("focused", "Start here"), ("formal", "Optional model checks"),
                         ("integration", "On the trusted integrated revision")]:
        if commands := report["commands"][group]:
            print(label)
            for command in commands:
                print("  " + command)


def main(argv=None):
    try:
        args = parse(argv)
        report = plan(ROOT, args)
    except SystemExit as error:
        return error.code
    except (ReviewError, UsageError) as error:
        print(f"review · {error}", file=sys.stderr)
        return 2
    except (ValueError, KeyError, TypeError, OSError, RuntimeError):
        print("review · Check trusted task, context and suite data before planning.", file=sys.stderr)
        return 1
    if args.json:
        print(json.dumps(report, indent=2))
    else:
        display(report)
    return 0
