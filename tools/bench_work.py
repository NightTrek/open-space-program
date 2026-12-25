"""Exercise contributor planning on synthetic tasks. No repository claims or files change."""
from argparse import ArgumentParser
import json
from pathlib import Path
import platform
import sys
import tempfile
from time import perf_counter, process_time

from pulls import report
from work import ledger
from work.graph import validate
from work.manifests import load_graph
from work.scopes import ScopeIndex


def item(number, needs, paths):
    return {"id": f"T-{number}", "goal": "ARCH-01", "paths": paths,
            "accept": "Run the subsystem test", "needs": needs}


def measure(action):
    start, cpu = perf_counter(), process_time()
    result = action()
    return result, {"wall_s": round(perf_counter() - start, 6),
                    "cpu_s": round(process_time() - cpu, 6)}


def exercise(size, participants):
    times = {}
    tasks = [item(n, [], [f"modules/{n}/"]) for n in range(size)]
    _, times["independent_validation"] = measure(lambda: validate(tasks, "ARCH-01"))
    # Simulate one contributor per independently owned feature and a sequence
    # of edits within each feature. First-wave claims belong to distinct paths.
    for n, task in enumerate(tasks):
        task["paths"] = [f"modules/{n % participants}/", f"tests/units/{n % participants}.gd"]
        if n >= participants:
            task["needs"].append(tasks[n - participants]["id"])
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        (root / "docs").mkdir()
        (root / "docs/design.md").write_text("ARCH-01", encoding="utf-8")
        (root / "tasks/work").mkdir(parents=True)
        (root / "tasks/work/list.json").write_text(json.dumps(tasks), encoding="utf-8")
        (rows, prior), times["parse_and_validate"] = measure(lambda: load_graph(root))
    unblocked, times["prerequisites"] = measure(lambda: prior.unblocked(set()))
    active = {key: rows[key] for key in unblocked}
    claims, times["index_claims"] = measure(lambda: ScopeIndex.from_records(active))

    def collisions():
        count = 0
        for n, task in enumerate(tasks):
            active_owner = tasks[n % participants]["id"]
            if claims.affected(task["paths"]) != {active_owner}:
                raise RuntimeError(f"Incorrect ownership at {task['id']}")
            count += int(active_owner != task["id"])
        return count
    conflicts, times["resolve_claims"] = measure(collisions)
    if len(unblocked) != participants or conflicts != size - participants:
        raise RuntimeError("Incorrect readiness or scope resolution")
    announcements = ({"number": n + 1, "branch": f"work/{key}"} for n, key in enumerate(sorted(active)))
    pulls, times["pull_snapshot"] = measure(lambda: report(rows, prior, announcements, summary=True))
    if pulls["announced"] != participants or pulls["overlap"] or pulls["ready_without_notice"]:
        raise RuntimeError("Incorrect pull request scope resolution")
    with tempfile.TemporaryDirectory() as tmp:
        database = Path(tmp) / "claims.db"

        def reserve_all():
            # One batched transaction measures index writes independently of
            # local disk flush time. CLI claim races are separate tests.
            with ledger.transaction(database) as db:
                for key in sorted(active):
                    ledger.acquire(db, dict(active[key], agent=key))

        def resolve_all():
            with ledger.transaction(database) as db:
                for n, row in enumerate(tasks):
                    if ledger.conflicts(db, row) != [tasks[n % participants]["id"]]:
                        raise RuntimeError(f"Incorrect persisted claim at {row['id']}")

        _, times["reserve_batch"] = measure(reserve_all)
        _, times["resolve_persisted_claims"] = measure(resolve_all)
        board_bytes = database.stat().st_size
    return {"tasks": size, "ready_before_claims": len(unblocked), "in_memory_claims": len(active),
            "board_bytes": board_bytes, "open_pull_snapshot": pulls["open_pulls"],
            "overlapping_successors": conflicts, "timings": times, "python": sys.version.split()[0],
            "platform": platform.platform()}


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--tasks", type=int, default=50_000)
    parser.add_argument("--participants", type=int, default=20_000)
    args = parser.parse_args()
    if not 0 < args.participants <= args.tasks:
        parser.error("Choose at least one task for each simulated participant")
    print(json.dumps(exercise(args.tasks, args.participants), indent=2))


if __name__ == "__main__":
    main()
