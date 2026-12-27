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
import threading
import time

from evidence import (collect_images, combine, copy_images, save_report, validate_berth,
                      validate_cases, validate_run)
from suites import Registry, Shard, decode_json, source_file

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
DEFAULT_PHASE_TIMEOUT = 45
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


def output_lines(output):
    """Split console records at CR or LF. Unicode line breaks are valid JSON data."""
    # Complete processes normally have translated newlines. Timeout output
    # may still contain carriage returns from a byte stream.
    return output.replace("\r\n", "\n").replace("\r", "\n").split("\n")


def diagnose(cases, minimum, code, output):
    issues = validate_cases(cases, minimum)
    if code:
        issues.append(f"exit code {code}")
    completed = False
    for line in output_lines(output):
        if line == "DONE" or line.startswith(("DONE ", "DONE\t")):
            if completed or line != f"DONE {len(cases)}":
                issues.append("duplicate or inconsistent completion marker")
            completed = True
        elif completed and line.startswith("CASE "):
            issues.append("case after completion marker")
        if "ERROR:" in line:
            issues.append(line)
    if not completed:
        issues.append("missing completion marker")
    return issues


def timeout_failure(phase, stop):
    # TimeoutExpired may retain raw bytes even for a text-mode subprocess.
    output = stop.output or ""
    if isinstance(output, bytes):
        output = output.decode("utf-8", errors="replace")
    return {"phase": phase, "problems": [str(stop)], "log": output}


# Forward the executable search path, locale and display configuration.
# A game process does not need the contributor's shell or CI environment.
CHILD_ENV = {
    "PATH", "SYSTEMROOT", "WINDIR", "COMSPEC", "PATHEXT", "LD_LIBRARY_PATH",
    "LANG", "LANGUAGE", "TZ", "DISPLAY", "XAUTHORITY", "WAYLAND_DISPLAY",
    "XDG_RUNTIME_DIR", "XDG_DATA_DIRS", "LIBGL_ALWAYS_SOFTWARE", "LP_NUM_THREADS",
    "DRI_PRIME", "GALLIUM_DRIVER", "MESA_LOADER_DRIVER_OVERRIDE", "VK_DRIVER_FILES",
    "MESA_SHADER_CACHE_DISABLE", "MESA_SHADER_CACHE_MAX_SIZE", "__NV_PRIME_RENDER_OFFLOAD",
    "__GLX_VENDOR_LIBRARY_NAME", "GODOT_SILENCE_ROOT_WARNING",
}


def profile(home):
    env = {k: v for k, v in os.environ.items() if k in CHILD_ENV or k.startswith("LC_")}
    return dict(env, HOME=home, XDG_DATA_HOME=home, XDG_CONFIG_HOME=home, XDG_CACHE_HOME=home,
                APPDATA=home, USERPROFILE=home, LOCALAPPDATA=home, TMPDIR=home, TEMP=home, TMP=home)


def run_phase(phase, minimum, renderer, env, timeout, project=ROOT):
    suite = REGISTRY.suites[REGISTRY.owner[phase]]
    print(f"Starting {phase} in {suite.script}", flush=True)
    result = {"cases": [], "errors": []}
    start = time.perf_counter()
    output = ""
    problems = []
    code = None
    try:
        source_file(project / "tests", suite.script)
        args = [GODOT, *renderer, "--path", str(project), "-s", "tests/" + suite.script, "--", phase]
        if "--headless" not in renderer and any(img.preview for img in suite.images):
            args.append("--preview")
        proc = subprocess.run(args, env=env, text=True, encoding="utf-8", stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, timeout=timeout)
        output, code = proc.stdout, proc.returncode
    except subprocess.TimeoutExpired as stop:
        failure = timeout_failure(phase, stop)
        output = failure["log"]
        problems.extend(failure["problems"])
    except (OSError, ValueError, subprocess.SubprocessError) as err:
        problems.append(str(err))

    # Decode partial output too. A timeout is always a failure, even if a
    # script printed all its assertions and then hung during shutdown.
    if output or code is not None:
        for number, line in enumerate(output_lines(output), 1):
            try:
                if line.startswith("CASE "):
                    case = decode_json(line[5:])
                    if not isinstance(case, dict):
                        raise ValueError("expected a case object")
                    case["phase"] = phase
                    result["cases"].append(case)
                elif line.startswith("BENCH "):
                    result["bench"] = decode_json(line[6:])
            except ValueError as exc:
                # A malformed record must not conceal a later failed case.
                problems.append(f"line {number}: {exc}")
        problems.extend(diagnose(result["cases"], minimum, code, output))
    if problems:
        result["errors"].append({"phase": phase, "problems": problems, "log": output})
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


def timing_hints(path, phases, engine, rendered):
    """Treat an old report as scheduling input only. Never follow paths in it."""
    if path is None:
        return {}
    try:
        if path.is_symlink() or not path.is_file():
            raise ValueError
        data = decode_json(path.read_text(encoding="utf-8"))
        if (not isinstance(data, dict) or data.get("ok") is not True or data.get("errors") != []
                or data.get("registry") != REGISTRY.revision or data.get("engine") != engine
                or data.get("rendered") is not rendered):
            raise ValueError
        durations = data.get("durations_s")
        if (not isinstance(durations, dict) or not phases.keys() <= durations.keys()
                or not durations.keys() <= REGISTRY.phases.keys()
                or any(type(t) not in (int, float) or t < 0 for t in durations.values())
                or not math.isfinite(sum(durations.values()))):
            raise ValueError
        return {name: durations[name] for name in phases}
    except (OSError, ValueError, OverflowError):
        print("Ignoring unavailable or incompatible timing hints. Using registry order.", file=sys.stderr)
        return {}


def execute(phases, renderer, home, jobs, timeout, project=ROOT, image_dir=None, *, timings=None,
            on_failure=None):
    """Run independent scripts in parallel, maintaining the order of every save chain."""
    groups = REGISTRY.journeys(phases).items()
    if jobs > 1 and timings:
        # Sort only complete save chains. Stable ties and the report itself
        # retain registry order, regardless of which worker finishes first.
        groups = sorted(groups, key=lambda group: -sum(timings[phase] for phase in group[1]))
    rendered = "--headless" not in renderer
    worker = threading.local()

    def view():
        # A platform without directory symlinks copies the inputs once per
        # active worker. Each journey starts with a new reports directory.
        if not hasattr(worker, "project"):
            worker.project = fresh_project(Path(tempfile.mkdtemp(dir=staging)), project)
        else:
            (worker.project / "reports").mkdir()
        return worker.project

    def journey(item):
        owner, names = item
        with tempfile.TemporaryDirectory(dir=home) as folder:
            user = Path(folder) / "profile"
            user.mkdir()
            env = profile(str(user))
            root = project
            if rendered:
                root = view()
                env["MESA_SHADER_CACHE_DIR"] = str(cache)
            records = {}
            for name in names:
                records[name] = run_phase(name, phases[name], renderer, env, timeout, root)
                if on_failure is not None and records[name]["errors"]:
                    # Observe here, before pool.map puts completed journeys back in order.
                    on_failure(name, rendered, timeout)
            if image_dir is not None:
                last = records[names[-1]]
                try:
                    last["screenshots"] = collect_images(REGISTRY.suites[owner], root, user, image_dir)
                except (OSError, ValueError) as exc:
                    print(f"{owner}: capture FAILED, {exc}", file=sys.stderr)
                    last["errors"].append({"phase": names[-1], "problems": [str(exc)]})
                    if on_failure is not None:
                        on_failure(names[-1], rendered, timeout, capture=True)
            if rendered:
                # Discard unregistered files as well as published captures.
                captures = root / "reports"
                if captures.exists() or captures.is_symlink():
                    captures.rename(Path(folder) / "captures")
            return records

    completed = {}
    with tempfile.TemporaryDirectory(dir=home) as staging:
        if rendered:
            cache = Path(staging) / "mesa"
            cache.mkdir()
        with ThreadPoolExecutor(max_workers=jobs) as pool:
            for records in pool.map(journey, groups):
                completed.update(records)
    return {name: completed[name] for name in phases}


def fresh_project(parent: Path, source_root: Path = ROOT) -> Path:
    """A fresh res://reports namespace keeps rendered jobs independent and excludes stale PNGs."""
    project = parent / "project"
    project.mkdir()
    (project / "reports").mkdir()
    # Share immutable input directories on local filesystems. Copy if the
    # platform does not grant symlink privileges.
    for source in source_root.iterdir():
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
        env=env, text=True, encoding="utf-8", stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
    data = [decode_json(row[6:]) for row in output_lines(bench.stdout) if row.startswith("BENCH ")]
    if bench.returncode or "ERROR:" in bench.stdout or len(data) != 1:
        raise ValueError(bench.stdout[-1200:])
    record = data[0]
    validate_berth(record, rendered)
    print("Berth workload:", record["status"])
    return record


def run(rendered=False, suite=None, jobs=1, timeout=DEFAULT_PHASE_TIMEOUT, *, shard=None, path=None, timings=None,
        on_failure=None):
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
            hints = timing_hints(timings, phases, report["engine"], rendered) if jobs > 1 else {}
            records = execute(phases, renderer, home, jobs, timeout, ROOT, images if rendered else None,
                              timings=hints, on_failure=on_failure)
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
                # Preserve the berth benchmark's separate, cold environment.
                project = fresh_project(Path(home), ROOT) if rendered else ROOT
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


def parse_options(args=None, description=__doc__):
    parser = argparse.ArgumentParser(description=description)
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
    parser.add_argument("--timings", type=Path, metavar="REPORT",
                        help="Use previous durations with --jobs to start long journeys first. Reruns every phase.")
    parser.add_argument("--phase-timeout", type=float, default=DEFAULT_PHASE_TIMEOUT,
                        help="Seconds per game process. Set 0 to disable the existing 45 s watchdog.")
    options = parser.parse_args(args)
    if options.jobs <= 0 or options.phase_timeout < 0 or not math.isfinite(options.phase_timeout):
        parser.error("Use a positive job count and a finite, nonnegative watchdog interval.")
    if options.report and options.report.suffix != ".json":
        parser.error("Use a .json report path.")
    if options.list_suites and (options.combine or options.report):
        parser.error("--list-suites prints to stdout and does not create reports.")
    return options


def invoke(options, *, on_failure=None):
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
                   shard=options.shard, path=options.report, timings=options.timings, on_failure=on_failure)
    except (OSError, ValueError) as exc:
        print(exc, file=sys.stderr)
        return 1


def main(args=None):
    return invoke(parse_options(args))


if __name__ == "__main__":
    sys.exit(main())
