"""Run from any directory. Keep player saves out of tests. Standard library only."""
import argparse
from collections import Counter
import json
import math
import os
from pathlib import Path
import platform
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
PHASES = {"unit": 202, "depart": 5, "arrive": 9, "receipt": 4, "corrupt": 7,
          "approach": 52, "capture": 66, "instruments": 36, "bench": 1,
          "miss": 16, "lock": 10, "settled": 5, "direct": 13, "guided": 15}
JOURNEYS = {
    "colonies": {"survey_launch": 17, "moon": 12, "landing": 11, "trek": 15,
                 "sample_return": 10, "second_visit": 7, "planet_launch": 17, "outer_port": 10, "home_port": 6},
    "program": {"assemble": 10, "recover": 9, "fleet": 8},
    "transfers": {"plot": 11, "rendezvous": 7},
    "dispatch": {"manifest": 13, "transit": 5, "berth": 8, "unload": 12, "return_trip": 13},
}
STANDALONE = {"approach", "capture", "instruments", "bench"}
INTEGRATION = {"flight": 155, "escape": 195, "yard": 76, "scenery": 30, "fleet_state": 38,
               "navigation": 116, "proximity": 138, "station": 25, "trade": 199, "trade_ui": 65, "voyages": 124,
               "routes": 514, "surface": 141, "expedition": 142, "expedition_safety": 85, "changing_target": 19, "window": 59}
PHASES.update(INTEGRATION)
SCRIPTS = {name: name for name in STANDALONE | INTEGRATION.keys()}
for journey, phases in JOURNEYS.items():
    PHASES.update(phases)
    SCRIPTS.update({phase: journey for phase in phases})


def selected_phases(suite):
    if suite is None:
        return PHASES.copy()
    phases = {name: n for name, n in PHASES.items() if SCRIPTS.get(name, "suite") == suite}
    if not phases:
        raise ValueError(f"No test suite named {suite}")
    return phases


def report_file(rendered, suite):
    kind = "rendered" if rendered else "checks"
    if suite:
        selected_phases(suite)
        kind += "-" + suite
    return ROOT / "reports" / (kind + ".json")


def required_images(suite):
    evidence = {
        "window": {"WINDOW." + kind + "." + name for kind in ("png", "light", "shade", "detail") for name in
                   ("vela", "cab", "crossing", "blue", "skein", "salt", "descent", "cruise", "transit",
                    "approach", "star", "orra", "plateau")},
        "surface": {"WORLD-02." + kind + "." + name for kind in ("visible", "render") for name in
                    ("descent", "landed", "eva", "rover", "outcrop", "ascent")},
        "station": {"LOOM." + kind + "." + name for kind in ("visible", "render") for name in
                    ("inbound", "closing", "capture", "locked", "paired")},
        "suite": {"RENDER.brake", "RENDER.capture", "RENDER.receipt"},
        "scenery": {"ART-01." + test + "." + name for test in ("render", "paint") for name in
                    ("pad", "launch", "stage", "orbit", "entry", "chute", "splash")},
        "trade_ui": {"TRADE_UI.render." + name for name in
                     ("shipments", "empty", "booked", "partial", "market", "workshop", "history")},
        "program": {"PROGRAM.visible_log_578", "PROGRAM.visible_log_779"},
    }
    for module, names in {
        "program": ("program", "shipyard", "liftoff", "flight", "map", "splashdown", "log"),
        "colonies": ("skein_course", "vela_escape", "skein_orbit", "deorbit", "brine_cut", "fieldwork",
                     "brine_rover", "expedition_log", "revisit", "orra_course", "deep_space", "orra_orbit",
                     "skein_scope", "orra_scope", "orbital_window", "lander_window", "orra_window"),
        "transfers": ("transfer", "stand-off"),
        "changing_target": ("remote_target",),
        "dispatch": ("shipment", "workshop", "market", "approach", "locked", "partial", "freight_log", "history"),
    }.items():
        evidence.setdefault(module, set()).update("PROGRAM.render." + name for name in names)
    return set.union(*evidence.values()) if not suite else evidence.get(suite, set())


def diagnose(cases, minimum, code, output):
    issues = []
    if code:
        issues.append(f"exit code {code}")
    if len(cases) < minimum:
        issues.append(f"{len(cases)} cases, expected at least {minimum}")
    if f"DONE {len(cases)}" not in output.splitlines():
        issues.append("missing or inconsistent completion marker")
    if "ERROR:" in output:
        issues.extend(line for line in output.splitlines() if "ERROR:" in line)
    for name, count in Counter(c["id"] for c in cases).items():
        if count > 1:
            issues.append("duplicate id " + name)
    for case in cases:
        if case["ok"] is not True:
            issues.append("failed id " + case["id"])
    return issues


def timeout_failure(phase, stop):
    # TimeoutExpired may retain raw bytes even for a text-mode subprocess.
    output = stop.output or ""
    if isinstance(output, bytes):
        output = output.decode("utf-8", errors="replace")
    return {"phase": phase, "problems": [str(stop)], "log": output}


def run(rendered=False, suite=None):
    report = {"ok": False, "cases": [], "errors": [], "os": platform.platform(),
              "suite": suite or "all", "rendered": rendered, "durations_s": {}}
    output_path = report_file(rendered, suite)
    output_path.parent.mkdir(exist_ok=True)
    phase = "engine"
    with tempfile.TemporaryDirectory() as home:
        env = dict(os.environ, HOME=home, XDG_DATA_HOME=home, XDG_CONFIG_HOME=home,
                   XDG_CACHE_HOME=home, APPDATA=home, USERPROFILE=home)
        try:
            report["engine"] = subprocess.check_output(
                [GODOT, "--version"], env=env, text=True, timeout=15).strip()
            if not report["engine"].startswith("4.7.2.stable"):
                raise ValueError(f"Expected Godot 4.7.2 stable, got {report['engine']}")
            renderer = ["--audio-driver", "Dummy"] if rendered else ["--headless"]
            for phase, minimum in selected_phases(suite).items():
                start = time.perf_counter()
                script = SCRIPTS.get(phase, "suite")
                proc = subprocess.run(
                    [GODOT, *renderer, "--path", str(ROOT), "-s", f"tests/{script}.gd", "--", phase],
                    env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=45)
                lines = proc.stdout.splitlines()
                cases = [json.loads(row[5:]) for row in lines if row.startswith("CASE ")]
                for case in cases:
                    case["phase"] = phase
                    if not case["ok"]:
                        print(case)
                report["cases"].extend(cases)
                for row in lines:
                    if row.startswith("BENCH "):
                        report["bench"] = json.loads(row[6:])
                issues = diagnose(cases, minimum, proc.returncode, proc.stdout)
                duration = time.perf_counter() - start
                report["durations_s"][phase] = duration
                print(f"{phase}: {len(cases)} checks {'FAILED' if issues else 'passed'} "
                      f"({duration:.2f} s)", flush=True)
                if issues:
                    report["errors"].append({"phase": phase, "problems": issues, "log": proc.stdout[-4000:]})
                    print(*issues, sep="\n")
                    print(proc.stdout[-1200:])
            if rendered:
                missing = sorted(required_images(suite) - {case["id"] for case in report["cases"]})
                if missing:
                    raise ValueError(f"Missing rendered journey evidence {missing}")
            if suite is None or suite == "bench":
                phase = "workload"
                bench = subprocess.run(
                    [GODOT, *renderer, "--path", str(ROOT), "-s", "bench/run.gd", "--", "--smoke"],
                    env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=45)
                data = [json.loads(row[6:]) for row in bench.stdout.splitlines() if row.startswith("BENCH ")]
                if bench.returncode or "ERROR:" in bench.stdout or len(data) != 1:
                    raise ValueError(bench.stdout[-1200:])
                record = report["berth"] = data[0]
                if record["workload"] != "berth/1":
                    raise ValueError("Unexpected workload")
                if rendered:
                    samples = sorted(record["frame_ms"])
                    if (not samples or any(not math.isfinite(x) or x <= 0 for x in samples)
                            or sum(samples) < 1999.999 or record["max_ms"] != samples[-1]
                            or not record["renderer"] or record["duration_s"] != 2.0):
                        raise ValueError("Invalid benchmark interval")
                    for rank in (50, 95, 99):
                        expected = samples[(rank * len(samples) + 99) // 100 - 1]
                        if not math.isclose(record[f"p{rank}_ms"], expected, abs_tol=1e-6):
                            raise ValueError("Invalid benchmark percentile")
                    if record["status"] != "smoke" or not record["adapter"] or min(samples) <= 0:
                        raise ValueError("Missing rendering evidence")
                elif record["status"] != "unsupported" or "frame_ms" in record:
                    raise ValueError("Headless driver reported frame times")
                print("Berth workload:", record["status"])
        except subprocess.TimeoutExpired as stop:
            problem = timeout_failure(phase, stop)
            report["errors"].append(problem)
            print(stop, file=sys.stderr)
            print(problem["log"][-1200:], file=sys.stderr)
        except (OSError, ValueError, subprocess.SubprocessError, KeyError) as err:
            print(err, file=sys.stderr)
            report["errors"].append(str(err))
    report["ok"] = not report["errors"]
    output_path.write_text(json.dumps(report, indent=2) + "\n")
    print(output_path, len(report["cases"]), "checks", report.get("bench", ""))
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rendered", action="store_true", help="Run with a display and verify rendered evidence")
    parser.add_argument("--suite", choices=sorted({"suite", *SCRIPTS.values()}),
                        help="Focused diagnostic run in an isolated report. Omit for full verification.")
    options = parser.parse_args()
    sys.exit(run(options.rendered, options.suite))
