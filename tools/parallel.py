"""Suggest independent starts from local declarations and optional open PR data. No writes."""
import argparse
from contextlib import nullcontext
import json
from pathlib import Path
import sqlite3
import sys

if __name__ == "__main__":
    sys.dont_write_bytecode = True

from pulls import announce, read_pulls
from work.batches import PlanError, plan
from work.claims import read_claims, store_path
from work.manifests import load_graph

ROOT = Path(__file__).resolve().parents[1]


def announcements(stream):
    """Preserve the public marker conventions without forwarding any free text."""
    try:
        for row in read_pulls(stream):
            number = row["number"]
            if "files" in row and not isinstance(row["files"], list):
                raise PlanError(f"Invalid file list on pull request {number}.")
            yield number, announce(row), row.get("files")
    except PlanError:
        raise
    except (ValueError, RecursionError):
        raise PlanError("Invalid pull request input. Check JSON lines, numbers and marker fields.") from None


def run(args):
    try:
        tasks, prior = load_graph(ROOT)
    except (OSError, ValueError, TypeError, KeyError, RecursionError):
        raise PlanError("Invalid local manifest graph. Check the trusted task definitions.") from None
    try:
        path = args.board.resolve() if args.board else store_path()
        present = path is not None and path.is_file()
        claims = read_claims(path)
    except (OSError, ValueError, TypeError, RuntimeError, sqlite3.Error):
        raise PlanError("Unable to read the local claims board.") from None
    source = nullcontext(sys.stdin if args.pulls == "-" else None)
    if args.pulls is not None and args.pulls != "-":
        source = Path(args.pulls).open(encoding="utf-8")
    with source as stream:
        result = plan(tasks, prior, claims, announcements(stream) if stream is not None else None,
                      selected=args.task, milestone=args.milestone, summary=args.summary)
    result["claims"]["board_present"] = present
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subset = parser.add_mutually_exclusive_group()
    subset.add_argument("--task", action="extend", nargs="+", metavar="ID", help="Limit both batches to these tasks")
    subset.add_argument("--milestone", help="Limit both batches to one milestone")
    parser.add_argument("--board", type=Path, help="Local SQLite claim snapshot, defaults to the linked worktree board")
    parser.add_argument("--pulls", metavar="FILE", help="Local PR pages or JSON lines, use - for stdin")
    parser.add_argument("--summary", action="store_true", help="Report counts only")
    args = parser.parse_args()
    try:
        print(json.dumps(run(args), sort_keys=True))
    except PlanError as error:
        parser.exit(1, f"Could not plan starts. {error}\n")
    except OSError:
        parser.exit(1, "Could not read the pull request file.\n")


if __name__ == "__main__":
    main()
