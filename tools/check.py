"""Run local game journeys in isolated profiles or combine their CI evidence."""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import math
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile
import time

from evidence import (collect_images, combine, copy_images, save_report, validate_berth,
                      validate_cases, validate_run)
from suites import Registry, Shard, decode_json, source_file

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
try:
    # Each selected script is checked on use. A focused run in a partial
    # checkout can still diagnose the domain currently being assembled.
    REGISTRY = Registry.read(ROOT / "tests", must_exist=False)
except ValueError as exc:
    if __name__ == "__main__":
        sys.exit(str(exc))
    raise

# Compatibility views for existing tooling. Registration lives in tests/suites/.
PHASES = dict(REGISTRY.phases)
SCRIPTS = {name: owner for name, owner in REGISTRY.owner.items() if owner != "suite"}
JOURNEYS = {key: REGISTRY.select(key) for key, suite in REGISTRY.suites.items()
            if key != "suite" and len(suite.phases) > 1}
STANDALONE = {"approach", "capture", "instruments", "bench"} & PHASES.keys()
INTEGRATION = {key: n for key, n in PHASES.items() if key in SCRIPTS
               and SCRIPTS[key] not in JOURNEYS and key not in STANDALONE}


def selected_phases(suite, shard=None):
    return REGISTRY.select(suite, shard)


def report_file(rendered, suite, shard=None):
    kind = "rendered" if rendered else "checks"
    if suite is not None:
        selected_phases(suite, shard)
        kind += "-" + suite
    if shard:
        return ROOT / "reports" / "shards" / f"{kind}-{shard.number}-of-{shard.total}.json"
    return ROOT / "reports" / (kind + ".json")


def required_images(suite):
    if suite is not None:
        return set(REGISTRY.suites[suite].evidence)
    return {case for row in REGISTRY.suites.values() for case in row.evidence}


def diagnose(cases, minimum, code, output):
    issues = validate_cases(cases, minimum)
    if code:
        issues.append(f"exit code {code}")
    if f"DONE {len(cases)}" not in output.splitlines():
        issues.append("missing or inconsistent completion marker")
    issues.extend(line for line in output.splitlines() if "ERROR:" in line)
    return issues


def timeout_failure(phase, stop):
    # TimeoutExpired may retain raw bytes even for a text-mode subprocess.
    output = stop.output or ""
    if isinstance(output, bytes):
        output = output.decode("utf-8", errors="replace")
    return {"phase": phase, "problems": [str(stop)], "log": output}


def profile(home):
    return dict(os.environ, HOME=home, XDG_DATA_HOME=home, XDG_CONFIG_HOME=home,
                XDG_CACHE_HOME=home, APPDATA=home, USERPROFILE=home,
                LOCALAPPDATA=home)


def run_phase(phase, minimum, renderer, env, timeout, project=ROOT):
    suite = REGISTRY.suites[REGISTRY.owner[phase]]
    print(f"Starting {phase} in {suite.script}", flush=True)
    result = {"cases": [], "errors": []}
    start = time.perf_counter()
    output = ""
    try:
        source_file(project / "tests", suite.script)
        args = [GODOT, *renderer, "--path", str(project), "-s", "tests/" + suite.script, "--", phase]
        if "--headless" not in renderer and any(img.preview for img in suite.images):
            args.append("--preview")
        proc = subprocess.run(args, env=env, text=True, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, timeout=timeout)
        output = proc.stdout
        for line in output.splitlines():
            if line.startswith("CASE "):
                case = decode_json(line[5:])
                case["phase"] = phase
                result["cases"].append(case)
            elif line.startswith("BENCH "):
                result["bench"] = decode_json(line[6:])
        problems = diagnose(result["cases"], minimum, proc.returncode, output)
        if problems:
            result["errors"].append({"phase": phase, "problems": problems, "log": output})
    except subprocess.TimeoutExpired as stop:
        result["errors"].append(timeout_failure(phase, stop))
    except (OSError, ValueError, subprocess.SubprocessError, KeyError, TypeError) as err:
        result["errors"].append({"phase": phase, "problems": [str(err)], "log": output})
    elapsed = time.perf_counter() - start
    result["seconds"] = elapsed
    summary = f"{phase}: {len(result['cases'])} checks {'FAILED' if result['errors'] else 'passed'} ({elapsed:.2f} s)"
    if result["errors"]:
        problem = result["errors"][0]
        summary += "\n" + "\n".join(problem["problems"])
        for case in result["cases"]:
            if not isinstance(case, dict) or not case.get("ok"):
                summary += "\n" + str(case)
        summary += "\n" + problem["log"][-1200:]
    print(summary, flush=True)
    return result


def execute(phases, renderer, home, jobs, timeout, project=ROOT, image_dir=None):
    """Run independent scripts in parallel, maintaining the order of every save chain."""
    groups = REGISTRY.journeys(phases)

    def journey(item):
        owner, names = item
        with tempfile.TemporaryDirectory(dir=home) as folder:
            env = profile(folder)
            records = {name: run_phase(name, phases[name], renderer, env, timeout, project) for name in names}
            if image_dir is not None:
                last = records[names[-1]]
                try:
                    last["screenshots"] = collect_images(REGISTRY.suites[owner], project, Path(folder), image_dir)
                except (OSError, ValueError) as exc:
                    print(f"{owner}: {exc}", file=sys.stderr)
                    last["errors"].append({"phase": names[-1], "problems": [str(exc)]})
            return records

    completed = {}
    with ThreadPoolExecutor(max_workers=jobs) as pool:
        for records in pool.map(journey, groups.items()):
            completed.update(records)
    return {name: completed[name] for name in phases}


def fresh_project(parent: Path) -> Path:
    """A fresh res://reports namespace keeps rendered jobs independent and excludes stale PNGs."""
    project = parent / "project"
    project.mkdir()
    (project / "reports").mkdir()
    # Share immutable input directories on local filesystems. Copy if the
    # platform does not grant symlink privileges.
    for source in ROOT.iterdir():
        if source.name.startswith(".") or source.name in {"build", "reports"} or source.is_symlink():
            continue
        target = project / source.name
        if source.is_file():
            shutil.copyfile(source, target)
        elif source.is_dir():
            try:
                target.symlink_to(source, target_is_directory=True)
            except OSError:
                shutil.copytree(source, target, symlinks=True)
    return project


def workload(renderer, project, env, timeout, rendered):
    bench = subprocess.run(
        [GODOT, *renderer, "--path", str(project), "-s", "bench/run.gd", "--", "--smoke"],
        env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
    data = [decode_json(row[6:]) for row in bench.stdout.splitlines() if row.startswith("BENCH ")]
    if bench.returncode or "ERROR:" in bench.stdout or len(data) != 1:
        raise ValueError(bench.stdout[-1200:])
    record = data[0]
    validate_berth(record, rendered)
    print("Berth workload:", record["status"])
    return record


def run(rendered=False, suite=None, jobs=1, timeout=45, *, shard=None, path=None):
    phases = selected_phases(suite, shard)
    output_path = path or report_file(rendered, suite, shard)
    images = output_path.with_suffix(".images") if path or shard or suite else output_path.parent
    report = {"ok": False, "cases": [], "errors": [], "os": platform.system(),
              "suite": suite or "all", "rendered": rendered, "durations_s": {},
              "phase_counts": {}, "screenshots": {}, "registry": REGISTRY.revision,
              "jobs": jobs, "phase_timeout_s": timeout}
    if shard:
        report["shard"] = shard.record()
    phase = "engine"
    with tempfile.TemporaryDirectory() as home:
        env = profile(home)
        try:
            report["engine"] = subprocess.check_output(
                [GODOT, "--version"], env=env, text=True, timeout=15).strip()
            if not report["engine"].startswith("4.7.2.stable"):
                raise ValueError(f"Expected Godot 4.7.2 stable, got {report['engine']}")
            renderer = ["--audio-driver", "Dummy"] if rendered else ["--headless"]
            project = fresh_project(Path(home)) if rendered else ROOT
            records = execute(phases, renderer, home, jobs, timeout, project, images if rendered else None)
            for phase, record in records.items():
                report["cases"].extend(record["cases"])
                report["errors"].extend(record["errors"])
                report["durations_s"][phase] = record["seconds"]
                report["phase_counts"][phase] = len(record["cases"])
                report["screenshots"].update(record.get("screenshots", {}))
                if "bench" in record:
                    report["bench"] = record["bench"]
            if "bench" in phases:
                phase = "workload"
                report["berth"] = workload(renderer, project, env, timeout, rendered)
            if not report["errors"]:
                validate_run(REGISTRY, report, phases)
        except subprocess.TimeoutExpired as stop:
            problem = timeout_failure(phase, stop)
            report["errors"].append(problem)
            print(stop, file=sys.stderr)
            print(problem["log"][-1200:], file=sys.stderr)
        except (OSError, ValueError, subprocess.SubprocessError, KeyError, TypeError) as err:
            print(err, file=sys.stderr)
            report["errors"].append(str(err))
        report["ok"] = not report["errors"]
        save_report(output_path, report, private_paths=(ROOT, Path(home)))
    print(output_path.name, len(report["cases"]), "checks", report.get("bench", ""))
    return 0 if report["ok"] else 1


def combine_reports(inputs, rendered=False, path=None):
    report, files = combine(inputs, REGISTRY)
    if rendered and not report["rendered"]:
        raise ValueError("Expected rendered shards")
    output = path or report_file(report["rendered"], None)
    if any(output.resolve() == source.resolve() for source in inputs):
        raise ValueError("Choose a combined report separate from every input")
    images = output.with_suffix(".images") if path else output.parent
    copy_images(images, files, report["screenshots"])
    save_report(output, report)
    print(output.name, len(report["cases"]), "checks from", report["shards"], "shards")
    return 0


def main(args=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rendered", action="store_true", help="Run with a display and verify rendered evidence")
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--suite", metavar="NAME",
                           help="Focused diagnostic run in an isolated report. See --list-suites.")
    selection.add_argument("--shard", type=Shard.parse, metavar="N/M", help="Run whole journeys on shard N of M")
    selection.add_argument("--combine", type=Path, nargs="+", metavar="REPORT",
                           help="Check all shard reports and their sibling .images folders offline")
    parser.add_argument("--list-suites", action="store_true",
                        help="Print selected suites, phase names and minimum case counts as JSON without running Godot")
    parser.add_argument("--report", type=Path, help="Override the output JSON path. Images go in a sibling .images folder.")
    parser.add_argument("--jobs", "-j", type=int, default=1,
                        help="Parallel game processes. Phases of a saved journey always run in order.")
    parser.add_argument("--phase-timeout", type=float, default=45,
                        help="Seconds per game process. Set 0 to disable the existing 45 s watchdog.")
    options = parser.parse_args(args)
    if options.jobs <= 0 or options.phase_timeout < 0 or not math.isfinite(options.phase_timeout):
        parser.error("Use a positive job count and a finite, nonnegative watchdog interval.")
    if options.report and options.report.suffix != ".json":
        parser.error("Use a .json report path.")
    if options.list_suites and (options.combine or options.report):
        parser.error("--list-suites prints to stdout and does not create reports.")
    try:
        if options.combine:
            return combine_reports(options.combine, options.rendered, options.report)
        if options.list_suites:
            phases = selected_phases(options.suite, options.shard)
            rows = {}
            for owner, names in REGISTRY.journeys(phases).items():
                suite = REGISTRY.suites[owner]
                source_file(ROOT / "tests", suite.script)
                rows[owner] = {"manifest": suite.manifest, "script": suite.script,
                               "phases": {name: phases[name] for name in names},
                               "rendered": len(suite.evidence), "screenshots": len(suite.images)}
            print(json.dumps({"registry": REGISTRY.revision, "suites": rows}, indent=2))
            return 0
        return run(options.rendered, options.suite, options.jobs, options.phase_timeout or None,
                   shard=options.shard, path=options.report)
    except (OSError, ValueError) as exc:
        print(exc, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
