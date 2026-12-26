"""Estimate whole-journey queues offline. Advisory only, pending human review.

    python3 tools/schedule.py -j 4 --summary reports/checks.json
    python3 tools/schedule.py -j 2 --rendered reports/rendered.json
    python3 tools/schedule.py -j 2 --previous-tests old/tests old/checks.json

Use ordinary check.py reports. Each input number counts from one. Unreadable,
incomplete, failed, incompatible and wrong-mode reports supply no samples.
With --previous-tests, a full report matching that trusted suite registry can
fill gaps for unchanged declarations. Manifests alone suffice. Current samples
take priority. A manifest match cannot authenticate a producer or game code.

Rank each journey's samples by total time, breaking ties by phase durations.
Use the middle run, or average the middle pair component by component. Counts
and observed ranges expose sparse history and outliers. One or two runs give
little protection. Unsampled phases borrow the median of per-journey average
phase costs. Without history, keep registry order, sketch workers using phase
counts and leave seconds unknown. Use comparable machines and concurrency.

Compare registry order with longest journeys first. Ties keep registry order,
then the lowest free worker number. Worker assignments predict a shared queue.
CI shard assignment stays unchanged. Estimates exclude setup, image collection,
the separate berth workload and changes in contention. Reordering can lose in
practice. A two-worker example with costs 3, 2, 2, 3, 2 takes six seconds in
registry order and seven longest-first. Only a predicted win changes the order.

A timings_input index identifies an original file producing the chosen order
with check.py --jobs N --timings FILE for the same selection, mode and engine.
Registry order needs no hints. A blend may have no matching file. Python users
can pass runner_timings(plan) to check.execute with the same canonical phases.
Repeated --suite models a Python subset. The check.py CLI takes only one.
Plans are never test evidence and the planner never runs a test. It checks
report data without opening any embedded paths or verifying image files.
"""
from __future__ import annotations

import argparse
from collections import Counter
from dataclasses import dataclass
import heapq
import json
import math
from pathlib import Path
import sys

if __name__ == "__main__":
    sys.dont_write_bytecode = True

from evidence import validate_run
from suites import Registry, Shard, read_json


@dataclass(frozen=True)
class Sample:
    index: int
    engine: str
    previous: bool
    times: dict[str, int | float]


def _scope(book: Registry, data: dict) -> dict[str, int]:
    name = data["suite"]
    if "shard" in data:
        raw = data["shard"]
        if (name != "all" or "shards" in data or not isinstance(raw, dict)
                or set(raw) != {"number", "total"}):
            raise ValueError("Invalid shard")
        return book.select(shard=Shard(**raw))
    if "shards" in data and (name != "all" or type(data["shards"]) is not int or data["shards"] < 1):
        raise ValueError("Invalid combined report")
    if not isinstance(name, str):
        raise ValueError("Missing suite")
    return book.select(None if name == "all" else name)


def _sample(path, index, registry, previous, phases, engine, rendered):
    """Only trust durations after matching the declared scope. Never open paths inside a report."""
    if path.is_symlink() or not path.is_file():
        return None, "unavailable"
    data = read_json(path)
    if not isinstance(data, dict) or data.get("ok") is not True or data.get("errors") != []:
        return None, "incomplete_or_failed"
    if data.get("rendered") is not rendered:
        return None, "different_mode"
    build = data["engine"]
    if not isinstance(build, str) or not build.strip() or (engine is not None and build != engine):
        return None, "different_engine"
    older = data["registry"] != registry.revision
    if older and (previous is None or data["registry"] != previous.revision
                  or data.get("suite") != "all" or "shard" in data):
        return None, "different_registry"
    book = previous if older else registry
    validate_run(book, data, _scope(book, data))
    durations = data["durations_s"]
    if not math.isfinite(sum(durations.values())):
        return None, "invalid"
    times = {p: durations[p] for p in phases if p in durations
             and (not older or book.suites.get(registry.owner[p]) == registry.suites[registry.owner[p]])}
    if not times:
        return None, "unrelated"
    return Sample(index, build, older, times), "previous" if older else "current"


def _history(paths, registry, previous, phases, engine, rendered):
    samples, inputs, seen = [], [], set()
    for index, path in enumerate(paths, 1):
        path = Path(path).absolute()
        if path in seen:
            inputs.append({"index": index, "status": "duplicate"})
            continue
        seen.add(path)
        try:
            sample, status = _sample(path, index, registry, previous, phases, engine, rendered)
        except (OSError, ValueError, KeyError, TypeError, RecursionError, OverflowError):
            # Neither file paths nor untrusted case IDs belong in the plan.
            sample, status = None, "invalid"
        inputs.append({"index": index, "status": status})
        if sample:
            samples.append(sample)
    if len({s.engine for s in samples}) > 1:
        raise ValueError("Different engine builds in the selected reports. Choose one with --engine.")
    return samples, inputs


def _middle(values):
    ordered = sorted(values)
    return ordered[(len(ordered) - 1) // 2], ordered[len(ordered) // 2]


def _mean(a, b):
    # Avoid overflowing the sum of two finite durations.
    return a + (b - a) * 0.5


def _estimate(groups, samples):
    observed, rates = {}, []
    for owner, phases in groups.items():
        # A validated sample covers a complete journey or none of it.
        history = [s for s in samples if phases[0] in s.times]
        if not history:
            continue
        chosen = [s for s in history if not s.previous] or history
        # The slow phase can move between sessions. Taking independent
        # phase medians can erase that work from the predicted total.
        profiles = [tuple(float(s.times[p]) for p in phases) for s in chosen]
        totals = [sum(row) for row in profiles]
        (_, left), (_, right) = _middle(zip(totals, profiles))
        profile = [_mean(a, b) for a, b in zip(left, right)]
        basis = "previous" if chosen[0].previous else "current"
        observed[owner] = profile, basis, len(chosen), [min(totals), max(totals)]
        rates.append(sum(profile) / len(phases))

    fallback = _mean(*_middle(rates)) if rates else None
    rows = []
    for owner, phases in groups.items():
        if owner in observed:
            profile, basis, count, span = observed[owner]
        else:
            profile = [fallback] * len(phases)
            basis, count, span = ("imputed" if rates else "unknown"), 0, None
        steps = [{"id": p, "estimate_s": t} for p, t in zip(phases, profile)]
        rows.append({"suite": owner, "phases": steps, "estimate_s": sum(profile) if rates else None,
                     "basis": basis, "samples": count, "observed_s": span})
    return rows


def _simulate(rows, jobs):
    # A worker keeps the whole profile chain until its last phase finishes.
    available = [(0.0, i + 1) for i in range(min(jobs, len(rows)))]
    queue, end = [], 0.0
    for row in rows:
        start, worker = heapq.heappop(available)
        known = row["estimate_s"] is not None
        finish = start + (row["estimate_s"] if known else len(row["phases"]))
        if not math.isfinite(finish):
            raise ValueError("Worker duration exceeds the finite range.")
        heapq.heappush(available, (finish, worker))
        queue.append(row | {"worker": worker, "start_s": start if known else None,
                            "finish_s": finish if known else None})
        end = max(end, finish)
    return queue, (None if rows and rows[0]["estimate_s"] is None else end)


def _matching_input(groups, ordered, samples):
    """check.py --timings sorts a complete matching selection with stable ties."""
    for sample in samples:
        if sample.previous or not all(p in sample.times for phases in groups.values() for p in phases):
            continue
        ranked = sorted(groups, key=lambda g: -sum(sample.times[p] for p in groups[g]))
        if ranked == ordered:
            return sample.index
    return None


def plan(registry: Registry, reports=(), *, jobs=1, rendered=False, suites=(), shard=None,
         engine=None, previous: Registry | None = None) -> dict:
    """Compare two submissions of the same selected phases in their declared groups."""
    if type(jobs) is not int or jobs < 1:
        raise ValueError("Choose a positive worker count.")
    if suites and shard:
        raise ValueError("Choose a shard or a suite selection.")
    wanted = set(suites or ())
    if wanted - registry.suites.keys():
        raise ValueError("Unknown suite. See check.py --list-suites.")
    phases = [p for p in registry.select(shard=shard) if not wanted or registry.owner[p] in wanted]
    groups = registry.journeys(phases)
    samples, inputs = _history(reports, registry, previous, phases, engine, rendered)
    rows = _estimate(groups, samples)
    normal, baseline = _simulate(rows, jobs)
    ranked, longest = normal, baseline
    if samples:
        ranked, longest = _simulate(sorted(rows, key=lambda r: -r["estimate_s"]), jobs)
    # A single runner never reorders work, regardless of rounding in the two sums.
    prefer = jobs > 1 and longest is not None and longest < baseline
    queue = ranked if prefer else normal
    hint = None
    if prefer and (len(wanted) <= 1 or len(wanted) == len(registry.suites)):
        hint = _matching_input(groups, [r["suite"] for r in queue], samples)
    return {"advisory": True, "registry": registry.revision, "rendered": rendered, "inputs": inputs,
            "jobs": jobs, "unused_workers": jobs - len({r["worker"] for r in queue}),
            "journey_count": len(groups), "phase_count": len(phases), "journeys": queue,
            "journeys_by_basis": dict(Counter(r["basis"] for r in rows)),
            "registry_s": baseline, "longest_first_s": longest, "makespan_s": longest if prefer else baseline,
            "order": "longest_first" if prefer else "registry", "timings_input": hint}


def runner_timings(result: dict) -> dict[str, float]:
    """Submission hints for check.execute. Empty preserves registry order."""
    if result["order"] == "registry":
        return {}
    return {p["id"]: p["estimate_s"] for r in result["journeys"] for p in r["phases"]}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("reports", nargs="*", type=Path, metavar="REPORT", help="Local check.py JSON files")
    parser.add_argument("-j", "--jobs", type=int, default=1, help="Positive worker count (default 1)")
    parser.add_argument("--rendered", action="store_true", help="Use only rendered runs (default headless)")
    parser.add_argument("--engine", metavar="BUILD", help="Use only this exact engine build")
    parser.add_argument("--previous-tests", type=Path, help="Trusted earlier tests/ directory for prior full runs")
    subset = parser.add_mutually_exclusive_group()
    subset.add_argument("--suite", action="append", default=[], metavar="NAME", help="Select a journey, repeatable")
    subset.add_argument("--shard", type=Shard.parse, metavar="N/M", help="Plan within an existing shard")
    parser.add_argument("--summary", action="store_true", help="Omit the detailed queue")
    options = parser.parse_args(argv)
    try:
        book = Registry.read(Path(__file__).resolve().parents[1] / "tests", must_exist=False)
        prior = Registry.read(options.previous_tests, must_exist=False) if options.previous_tests else None
        result = plan(book, options.reports, jobs=options.jobs, rendered=options.rendered, suites=options.suite,
                      shard=options.shard, engine=options.engine, previous=prior)
        if options.summary:
            del result["journeys"]
        print(json.dumps(result, allow_nan=False, indent=2))
    except (OSError, ValueError) as exc:
        parser.exit(1, f"Could not plan journeys. {exc}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
