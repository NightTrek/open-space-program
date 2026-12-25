"""Run from any directory. Keep player saves out of tests. Standard library only."""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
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
    "funded_flight": {"grant_build": 5, "grant_collect": 9, "grant_stage": 6, "grant_recover": 9, "grant_settle": 6},
    "agency_ui": {"watch_board": 6, "watch_rescue": 11, "watch_release": 10, "watch_paid": 12, "watch_survey": 6},
    "aviation": {"air_controls": 101, "air_delivery": 37, "air_divert": 8, "air_recovery": 16, "air_anchor": 49},
    "aviation_ui": {"air_ui_controls": 48, "air_ui_pilot": 23, "air_ui_delivery": 17, "air_ui_drills": 16},
    "mission": {"air_manifest": 9, "air_handover": 21, "air_receipt": 9, "air_loss": 8, "air_rescue": 7},
    "bay_flight": {"bay_build": 9, "bay_orbit": 11, "bay_return": 8},
    "colonies": {"survey_launch": 17, "moon": 12, "landing": 11, "trek": 15,
                 "sample_return": 10, "second_visit": 7, "planet_launch": 17, "outer_port": 10, "home_port": 6},
    "program": {"assemble": 10, "recover": 9, "fleet": 8},
    "transfers": {"plot": 11, "rendezvous": 7},
    "dispatch": {"manifest": 13, "transit": 5, "berth": 8, "unload": 12, "return_trip": 13},
}
STANDALONE = {"approach", "capture", "instruments", "bench"}
INTEGRATION = {"air_art": 35, "air_service": 81, "rescue_cargo": 25, "observatory": 56,
               "research": 206, "research_ui": 44, "lab_integration": 150, "crew": 164, "crew_ui": 36,
               "structures": 132, "structure_ui": 44, "separation": 186, "separation_ui": 28,
               "campaign": 388, "campaign_ui": 42, "agency": 60,
               "service": 294, "service_ui": 54, "services": 105, "shore": 26, "inheritance": 38,
               "relay": 192, "relay_ui": 27, "bay": 75,
               "flight": 155, "escape": 195, "yard": 76, "scenery": 30, "fleet_state": 38,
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
        "campaign_ui": {"CAMPAIGN_UI." + name + ".visible" for name in
                        ("open", "no_ship", "building", "service", "receipt", "inspection", "missed")},
        "separation_ui": {"RELEASE." + kind + "." + name for kind in ("capture", "light", "warm")
                          for name in ("deck", "climb", "armed", "split", "canopy", "ocean")},
        "research_ui": {"RESEARCH_UI." + name + ".visible" for name in
                        ("empty", "blank", "queued", "forecast", "citations", "trial", "history", "sample")},
        "crew_ui": {"CREW-UI." + kind + "." + name for kind in ("png", "profile", "controls") for name in
                    ("roster", "transfer", "rescue", "returned")},
        "service_ui": {"SERVICE_UI." + kind.format(name) for name in
                       ("empty", "terms", "reserved", "missed", "delegated") for kind in
                       ("png.{}", "paint.{}.0", "paint.{}.1", "paint.{}.2")},
        "air_art": {"AIR-ART." + kind + "." + name for kind in ("png", "livery", "environment") for name in
                    ("departure", "cockpit", "exterior", "bank", "transit", "final", "arrival", "water")},
        "aviation_ui": {"AIR-UI." + kind + "." + name for kind in ("png", "rendered") for name in
                        ("ready", "targets", "bank", "final", "delivery", "water")},
        "bay": {"BAY." + kind + "." + name for kind in ("png", "sun", "shade", "detail") for name in
                ("yard", "separate", "engine", "balance", "loads", "payload", "walkaround", "petrel")},
        "relay_ui": {"RELAY_UI." + name + ".visible" for name in
                     ("empty", "eclipse", "queued", "received", "sun", "quarter")},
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
        "structure_ui": ("structure_preview", "structure_pair", "structure_asymmetric", "structure_ring",
                         "structure_yard", "structure_fitting_0", "structure_fitting_1"),
        "funded_flight": ("grant_build", "grant_jobs", "grant_armed", "grant_follow", "grant_parts",
                          "grant_rebate", "grant_journal"),
        "agency_ui": ("watch_desk", "watch_transfer", "watch_rescue", "watch_forecast", "watch_release",
                      "watch_paid", "watch_shore", "watch_trial", "watch_history", "watch_orbit"),
        "mission": ("airfield", "island_run", "mixed_flight", "air_trade", "air_relay", "relay_receipt",
                    "air_return", "air_loss", "water_takeoff"),
        "bay_flight": ("bay_build", "bay_orbit", "bay_return"),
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


def profile(home):
    return dict(os.environ, HOME=home, XDG_DATA_HOME=home, XDG_CONFIG_HOME=home,
                XDG_CACHE_HOME=home, APPDATA=home, USERPROFILE=home,
                LOCALAPPDATA=home)


def run_phase(phase, minimum, renderer, env, timeout):
    script = SCRIPTS.get(phase, "suite")
    print(f"Starting {phase} in {script}.gd", flush=True)
    result = {"cases": [], "errors": []}
    start = time.perf_counter()
    output = ""
    try:
        proc = subprocess.run(
            [GODOT, *renderer, "--path", str(ROOT), "-s", f"tests/{script}.gd", "--", phase],
            env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        output = proc.stdout
        for line in output.splitlines():
            if line.startswith("CASE "):
                case = json.loads(line[5:])
                case["phase"] = phase
                result["cases"].append(case)
            elif line.startswith("BENCH "):
                result["bench"] = json.loads(line[6:])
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


def execute(phases, renderer, home, jobs, timeout):
    """Run independent scripts in parallel, maintaining the order of every save chain."""
    groups = {}
    for phase in phases:
        groups.setdefault(SCRIPTS.get(phase, "suite"), []).append(phase)

    def journey(names):
        with tempfile.TemporaryDirectory(dir=home) as folder:
            env = profile(folder)
            return {name: run_phase(name, phases[name], renderer, env, timeout) for name in names}

    completed = {}
    with ThreadPoolExecutor(max_workers=jobs) as pool:
        for records in pool.map(journey, groups.values()):
            completed.update(records)
    return {name: completed[name] for name in phases}


def run(rendered=False, suite=None, jobs=1, timeout=45):
    report = {"ok": False, "cases": [], "errors": [], "os": platform.platform(),
              "suite": suite or "all", "rendered": rendered, "durations_s": {}}
    output_path = report_file(rendered, suite)
    output_path.parent.mkdir(exist_ok=True)
    phase = "engine"
    with tempfile.TemporaryDirectory() as home:
        env = profile(home)
        report.update(jobs=jobs, phase_timeout_s=timeout)
        try:
            report["engine"] = subprocess.check_output(
                [GODOT, "--version"], env=env, text=True, timeout=15).strip()
            if not report["engine"].startswith("4.7.2.stable"):
                raise ValueError(f"Expected Godot 4.7.2 stable, got {report['engine']}")
            renderer = ["--audio-driver", "Dummy"] if rendered else ["--headless"]
            records = execute(selected_phases(suite), renderer, home, jobs, timeout)
            for phase, record in records.items():
                report["cases"].extend(record["cases"])
                report["errors"].extend(record["errors"])
                report["durations_s"][phase] = record["seconds"]
                if "bench" in record:
                    report["bench"] = record["bench"]
            if rendered:
                missing = sorted(required_images(suite) - {case["id"] for case in report["cases"]})
                if missing:
                    raise ValueError(f"Missing rendered journey evidence {missing}")
            if suite is None or suite == "bench":
                phase = "workload"
                bench = subprocess.run(
                    [GODOT, *renderer, "--path", str(ROOT), "-s", "bench/run.gd", "--", "--smoke"],
                    env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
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
    parser.add_argument("--jobs", "-j", type=int, default=1,
                        help="Parallel game processes. Phases of a saved journey always run in order.")
    parser.add_argument("--phase-timeout", type=float, default=45,
                        help="Seconds per game process. Set 0 to disable the existing 45 s watchdog.")
    options = parser.parse_args()
    if options.jobs <= 0 or options.phase_timeout < 0 or not math.isfinite(options.phase_timeout):
        parser.error("Use a positive job count and a finite, nonnegative watchdog interval.")
    sys.exit(run(options.rendered, options.suite, options.jobs, options.phase_timeout or None))
