"""Rehearse guarded handoffs and their effect on two successive work batches.

bench_work.py measures indexing and test_parallel.py --measure times plans.
This exercise follows delayed releases across two committed replacements
into the planner. Invalid agent counts exit 2 before creating a board.
"""
import argparse
import json
from pathlib import Path
import sqlite3
import sys
import tempfile
from time import perf_counter

from parallel import announcements
from work import claims, ledger
from work.batches import plan
from work.graph import validate

ASSUMPTIONS = ("Synthetic inputs, one process, serial SQLite batches in temporary storage. "
               "No network, concurrent writers or estimate of real contributor throughput.")


class Mismatch(Exception):
    """Fixed diagnostics only. Never include a path, claim or receipt."""


def release(db, row):
    ledger.release(db, row["id"], row["agent"], generation=row["generation"])


def handoffs(path, starts):
    with ledger.transaction(path) as db:
        current = [ledger.acquire(db, dict(row, agent=str(i)), guarded=True)["claimed"]
                   for i, row in enumerate(starts)]
    delayed = []
    for _ in range(2):
        delayed.extend(current)
        with ledger.transaction(path) as db:
            for i, row in enumerate(current):
                previous = row["generation"]
                release(db, row)
                current[i] = ledger.acquire(db, row, guarded=True)["claimed"]
                if current[i]["generation"] == previous:
                    raise Mismatch("A guarded replacement reused its predecessor's receipt.")
    # Later retries arrive first. Each must fail specifically on generation.
    refused = 0
    with ledger.transaction(path) as db:
        for row in reversed(delayed):
            try:
                release(db, row)
            except ValueError as exc:
                if str(exc) != f"Claim generation mismatch for {row['id']}":
                    raise
                refused += 1
            else:
                raise Mismatch("A delayed release cleared a replacement.")
    if claims.read_claims(path) != {row["id"]: row for row in current}:
        raise Mismatch("A replacement changed after a delayed release.")
    with ledger.transaction(path) as db:
        for i, row in enumerate(current):
            if i % 5:
                release(db, row)
    held = claims.read_claims(path)
    if held != {row["id"]: row for row in current[::5]}:
        raise Mismatch("The final board differs from the intended handoff.")
    return held, len(delayed), refused


def pulls(agents):
    # Every fifth task stays held. The next three receive a draft, a rename
    # or a change limited to the successor. The last has no outside activity.
    for i in range(agents):
        if i % 5 == 1:
            yield json.dumps(dict(number=i + 1, draft=True, branch=f"work/A-{i}"))
        elif i % 5 == 2:
            change = dict(status="renamed", filename=f"moved/{i}", previous_filename=f"modules/{i}/part.gd")
            yield json.dumps(dict(number=i + 1, files=[change]))
        elif i % 5 == 3:
            yield json.dumps(dict(number=i + 1, files=[f"notes/{i}.md"]))


def exercise(agents):
    start = perf_counter()
    starts = [dict(id=f"A-{i}", goal="LAB", accept="build", needs=[], paths=[f"modules/{i}"])
              for i in range(agents)]
    follow = [dict(id=f"B-{i}", goal="LAB", accept="check", needs=[f"A-{i}"],
                   paths=[f"modules/{i}/check.gd", f"notes/{i}.md"]) for i in range(agents)]
    prior = validate(starts + follow, "LAB")
    tasks = {row["id"]: row for row in starts + follow}
    with tempfile.TemporaryDirectory() as folder:
        held, reissued, refused = handoffs(Path(folder).resolve() / "claims.db", starts)
    if reissued != 2 * agents or refused != reissued:
        raise Mismatch("Incomplete coverage of delayed releases.")

    def expected(prefix, groups):
        return sorted(f"{prefix}-{i}" for i in range(agents) if i % 5 in groups)

    control = plan(tasks, prior, held)
    ready = expected("A", (1, 2, 3, 4))
    if control["batch"] != ready or control["next_if_batch_recorded"] != expected("B", (1, 2, 3, 4)):
        raise Mismatch("The control plan differs from the released tasks.")
    mixed = plan(tasks, prior, held, announcements(pulls(agents)))
    drafts, renames, later = (len(range(i, agents, 5)) for i in (1, 2, 3))
    if (mixed["pulls"]["open"] != drafts + renames + later
            or mixed["ready"] != ready or mixed["batch"] != expected("A", (3, 4))
            or mixed["next_if_batch_recorded"] != expected("B", (4,))):
        raise Mismatch("Unexpected start or successor after adding pull requests.")
    return dict(status="passed", agents=agents, tasks=len(tasks), guarded_reissues=reissued,
                delayed_releases_refused=refused, active_claims=len(held), control_batch=len(control["batch"]),
                open_pulls=mixed["pulls"]["open"], drafts=drafts, renames=renames,
                successor_changes=later, ready=len(mixed["ready"]),
                batch=len(mixed["batch"]), next_if_batch_recorded=len(mixed["next_if_batch_recorded"]),
                wall_s=round(perf_counter() - start, 4), assumptions=ASSUMPTIONS)


class Parser(argparse.ArgumentParser):
    def error(self, message):
        raise ValueError  # An invalid option can include private text.


def main(argv=None):
    parser = Parser(prog="python3 tools/dev.py exercise", description=__doc__, allow_abbrev=False)
    parser.add_argument("--agents", type=int, required=True, help="number of synthetic workers")
    parser.add_argument("--json", action="store_true")
    try:
        args = parser.parse_args(argv)
        if args.agents < 1:
            raise ValueError
    except SystemExit as error:
        return error.code
    except ValueError:
        print("Supply --agents with a positive integer and optionally --json.", file=sys.stderr)
        return 2
    try:
        result = exercise(args.agents)
    except (Mismatch, OSError, sqlite3.Error, KeyError, TypeError, ValueError, OverflowError) as error:
        reason = str(error) if isinstance(error, Mismatch) else "Cannot complete the local handoff exercise."
        result = dict(status="failed", error=reason, assumptions=ASSUMPTIONS)
    if args.json:
        print(json.dumps(result, indent=2))
    elif "error" in result:
        print(result["error"], file=sys.stderr)
    else:
        print(("Synthetic workers {agents} · Tasks {tasks} · Elapsed {wall_s} s\n"
               "Guarded reissues {guarded_reissues} · Delayed releases refused {delayed_releases_refused}\n"
               "Claims retained {active_claims} · Starts without pull requests {control_batch}\n"
               "Open pulls {open_pulls} · Drafts {drafts} · Renames {renames} · Successor changes {successor_changes}\n"
               "Locally ready {ready} · Starts {batch} · Conditional successors {next_if_batch_recorded}\n"
               "{assumptions}").format(**result))
    return int(result["status"] != "passed")
