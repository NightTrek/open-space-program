"""Summarize a saved check.py report or a set of shards without running tests."""
from __future__ import annotations

import argparse
from collections import defaultdict
import json
from pathlib import Path
import re
import sys
from typing import Iterable

from evidence import _duration, validate_run
from suites import Registry, Shard, read_json


def _selection(report, registry):
    """Use only the checkout's assignment, never a worker-supplied phase list."""
    suite = report.get("suite")
    if not isinstance(suite, str) or not isinstance(report.get("rendered"), bool):
        raise ValueError
    if "shards" in report and (suite != "all" or "shard" in report
                               or type(report["shards"]) is not int or report["shards"] < 1):
        raise ValueError
    if "shard" in report:
        part = report["shard"]
        if suite != "all" or not isinstance(part, dict) or set(part) != {"number", "total"}:
            raise ValueError
        shard = Shard(part["number"], part["total"])
        return "shards", shard, registry.select(shard=shard)
    if suite == "all":
        return "full", None, registry.select()
    return "focused", None, registry.select(suite)


def _image_metadata(entry, filename):
    """Check the public PNG index format without opening any artifact paths."""
    return (isinstance(entry, dict) and entry.keys() == {"file", "bytes", "width", "height", "sha256"}
            and entry["file"] == filename
            and all(type(entry[key]) is int and entry[key] > 0 for key in ("bytes", "width", "height"))
            and isinstance(entry["sha256"], str)
            and re.fullmatch(r"[0-9a-f]{64}", entry["sha256"]) is not None)


def _inspect(report, registry, phases, issues):
    """Recover known failures even if other rows or the success flag are wrong."""
    failed, cases = set(), defaultdict(set)
    missing = set()
    for key in ("errors", "cases"):
        rows = report.get(key)
        if not isinstance(rows, list):
            issues.add(f"missing or invalid {key}")
            continue
        for row in rows:
            phase = row.get("phase") if isinstance(row, dict) else None
            if not isinstance(phase, str) or phase not in phases:
                issues.add("unknown or unassigned phase")
                continue
            if key == "errors" or row.get("ok") is False:
                failed.add(phase)
            if key == "cases":
                case = row.get("id")
                if not isinstance(case, str) or not case or not isinstance(row.get("ok"), bool):
                    issues.add("invalid case")
                    continue
                if case in cases[phase]:
                    issues.add("duplicate case ID")
                    missing.add(phase)
                cases[phase].add(case)

    if report["rendered"]:
        images = report.get("screenshots")
        for owner, names in registry.journeys(phases).items():
            suite = registry.suites[owner]
            present = set().union(*(cases[name] for name in names))
            if (not suite.evidence <= present or not isinstance(images, dict)
                    or any(not _image_metadata(images.get(img.case), img.filename) for img in suite.images)):
                issues.add(f"missing rendered evidence for {owner}")
    if "bench" in phases and "berth" not in report:
        issues.add("missing benchmark evidence")

    if report.get("ok") is True:
        if failed or report.get("errors") != []:
            issues.add("contradictory success flag")
        try:
            validate_run(registry, report, phases)
        except (ValueError, OverflowError):
            # Validator exceptions can contain raw case IDs or other private text.
            issues.add("incomplete or invalid evidence")
    elif report.get("ok") is not False or not failed:
        issues.add("missing or unattributed result")

    # A worker may have stopped mid-journey. Never promote absent dependents
    # to failures or let a nonempty prefix stand in for all the expected cases.
    declared = report.get("phase_counts")
    durations = report.get("durations_s")
    for name, minimum in phases.items():
        if (len(cases[name]) < minimum or not isinstance(declared, dict)
                or type(declared.get(name)) is not int or declared[name] != len(cases[name])):
            missing.add(name)
        if not isinstance(durations, dict) or not _duration(durations.get(name)):
            issues.add("missing or invalid phase duration")
            missing.add(name)
    return failed, missing


def rerun(registry: Registry, phase: str, rendered: bool | None) -> dict:
    """Derive a diagnostic command from a trusted assignment. Mixed modes need review."""
    suite = registry.owner[phase]
    command = f"python3 tools/check.py --suite {suite}"
    if rendered is None:
        command = None
    elif rendered:
        command += " --rendered"
    return {"suite": suite, "phase": phase, "command": command}


def summarize(paths: Iterable[Path], registry: Registry) -> dict:
    """Return shareable identifiers and fixed diagnostics, excluding report text."""
    issues, scopes, modes, engines = set(), set(), set(), set()
    shards, totals, unsharded = set(), set(), set()
    failed, assigned, missing = defaultdict(set), set(), set()
    reported_failure = False
    for path in paths:
        try:
            report = read_json(path)
        except ValueError:
            issues.add("unreadable or invalid JSON")
            continue
        if not isinstance(report, dict) or report.get("registry") != registry.revision:
            issues.add("missing or incompatible registry")
            continue
        try:
            scope, shard, phases = _selection(report, registry)
        except ValueError:
            issues.add("unknown or invalid report scope")
            continue
        scopes.add(scope)
        modes.add(report["rendered"])
        engine = report.get("engine")
        if isinstance(engine, str) and engine.startswith("4.7.2.stable"):
            engines.add(engine)
        else:
            issues.add("missing or incompatible engine")

        if shard:
            totals.add(shard.total)
            if shard.number in shards:
                issues.add("duplicate shard")
            shards.add(shard.number)
        elif report["suite"] in unsharded:
            issues.add("duplicate report")
        else:
            unsharded.add(report["suite"])
        failures, gaps = _inspect(report, registry, phases, issues)
        reported_failure = reported_failure or report.get("ok") is False
        for phase in failures:
            failed[phase].add(report["rendered"])
        assigned.update(phases)
        missing.update(gaps)

    if not scopes:
        issues.add("no usable reports")
    if any(len(values) > 1 for values in (scopes, totals, modes, engines)):
        issues.add("incompatible reports")
    # The total is untrusted. Count missing workers without constructing range(total).
    missing_shards = next(iter(totals)) - len(shards) if len(totals) == 1 else 0
    if missing_shards:
        issues.add("missing shards")
        missing.update(registry.phases.keys() - assigned)
    if missing:
        issues.add("missing phase evidence")

    first = None
    if failed:
        phase = next(name for name in registry.phases if name in failed)
        phase_modes = failed[phase]
        first = rerun(registry, phase, next(iter(phase_modes)) if len(phase_modes) == 1 else None)

    return {
        "status": "failure" if failed or reported_failure else "incomplete" if issues else "no_failure_reported",
        "scope": next(iter(scopes)) if len(scopes) == 1 else None,
        "order": "registry",
        "first_failure": first,
        # Elapsed seconds are durations, not comparable start times.
        "timing_ambiguous": bool(missing_shards) or len({registry.owner[name] for name in failed}) > 1,
        "missing_phases": [name for name in registry.phases if name in missing],
        "missing_shards": missing_shards,
        "issues": sorted(issues),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__, epilog=(
        "Order follows the registry, not wall time. This checks JSON only, never screenshot files. "
        "Exit 1 for an observed failure, 2 for incomplete evidence, 0 for no failure in the reported scope."))
    parser.add_argument("reports", type=Path, nargs="+", metavar="REPORT")
    args = parser.parse_args()
    try:
        registry = Registry.read(Path(__file__).resolve().parents[1] / "tests", must_exist=False)
    except (OSError, ValueError):
        parser.exit(2, "Cannot read the local suite registry.\n")
    result = summarize(args.reports, registry)
    print(json.dumps(result, indent=2))
    return {"failure": 1, "incomplete": 2, "no_failure_reported": 0}[result["status"]]


if __name__ == "__main__":
    sys.exit(main())
