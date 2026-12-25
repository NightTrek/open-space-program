"""Run from any directory. Keep player saves out of tests. Standard library only."""
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
REPORT = ROOT / "reports" / "checks.json"
PHASES = {"unit": 202, "depart": 5, "arrive": 9, "receipt": 4, "corrupt": 7}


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
            for phase, minimum in PHASES.items():
                proc = subprocess.run(
                    [GODOT, "--headless", "--path", str(ROOT), "-s", "tests/suite.gd", "--", phase],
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
        except (OSError, ValueError, subprocess.SubprocessError, KeyError) as err:
            print(err, file=sys.stderr)
            report["errors"].append(str(err))
    report["ok"] = not report["errors"]
    REPORT.write_text(json.dumps(report, indent=2) + "\n")
    print(REPORT, report.get("bench", ""))
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    sys.exit(run())
