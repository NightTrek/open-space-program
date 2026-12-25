"""Run from any directory. Keep player saves out of tests. Standard library only."""
import json
import math
import os
from pathlib import Path
import platform
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
RENDERED = "--rendered" in sys.argv
REPORT = ROOT / "reports" / ("rendered.json" if RENDERED else "checks.json")
PHASES = {"unit": 202, "depart": 5, "arrive": 9, "receipt": 4, "corrupt": 7,
          "approach": 52, "capture": 66, "instruments": 36, "bench": 1,
          "miss": 16, "lock": 10, "settled": 5, "direct": 13, "guided": 15}
PROGRAM = {"assemble": 10, "recover": 9, "fleet": 8}
PHASES.update({"flight": 153, "yard": 76, "scenery": 30, "fleet_state": 38, **PROGRAM})
STANDALONE = {"approach", "capture", "instruments", "bench", "flight", "yard", "scenery", "fleet_state"}


def run():
    report = {"ok": False, "cases": [], "errors": [], "os": platform.platform()}
    REPORT.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as home:
        env = dict(os.environ, HOME=home, XDG_DATA_HOME=home, XDG_CONFIG_HOME=home,
                   XDG_CACHE_HOME=home, APPDATA=home, USERPROFILE=home)
        try:
            report["engine"] = subprocess.check_output(
                [GODOT, "--version"], env=env, text=True, timeout=15).strip()
            if not report["engine"].startswith("4.7.2.stable"):
                raise ValueError(f"Expected Godot 4.7.2 stable, got {report['engine']}")
            renderer = ["--audio-driver", "Dummy"] if RENDERED else ["--headless"]
            for phase, minimum in PHASES.items():
                script = phase if phase in STANDALONE else "program" if phase in PROGRAM else "suite"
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
                failed = (proc.returncode or len(cases) < minimum or
                          len({c["id"] for c in cases}) != len(cases) or
                          f"DONE {len(cases)}" not in lines or "ERROR:" in proc.stdout or
                          any(not c["ok"] for c in cases))
                print(f"{phase}: {len(cases)} checks {'FAILED' if failed else 'passed'}")
                if failed:
                    report["errors"].append({"phase": phase, "log": proc.stdout[-4000:]})
                    print(proc.stdout[-1200:])
            if RENDERED:
                required = {"RENDER.brake", "RENDER.capture", "RENDER.receipt"}
                required.update("PROGRAM.render." + name for name in
                                ("program", "shipyard", "liftoff", "flight", "map", "splashdown", "log"))
                required.update("ART-01." + test + "." + name for test in ("render", "paint") for name in
                                ("pad", "launch", "stage", "orbit", "entry", "chute", "splash"))
                required.update({"PROGRAM.visible_log_578", "PROGRAM.visible_log_779"})
                missing = sorted(required - {case["id"] for case in report["cases"]})
                if missing:
                    raise ValueError(f"Missing rendered journey evidence {missing}")
            bench = subprocess.run(
                [GODOT, *renderer, "--path", str(ROOT), "-s", "bench/run.gd", "--", "--smoke"],
                env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=45)
            data = [json.loads(row[6:]) for row in bench.stdout.splitlines() if row.startswith("BENCH ")]
            if bench.returncode or "ERROR:" in bench.stdout or len(data) != 1:
                raise ValueError(bench.stdout[-1200:])
            record = report["berth"] = data[0]
            if record["workload"] != "berth/1":
                raise ValueError("Unexpected workload")
            if RENDERED:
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
        except (OSError, ValueError, subprocess.SubprocessError, KeyError) as err:
            print(err, file=sys.stderr)
            report["errors"].append(str(err))
    report["ok"] = not report["errors"]
    REPORT.write_text(json.dumps(report, indent=2) + "\n")
    print(REPORT, report.get("bench", ""))
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    sys.exit(run())
