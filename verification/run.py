"""Run optional bounded checks and their failure controls. Pass --prove to also use Z3."""
import argparse
import json
from pathlib import Path
import re
import sqlite3
import subprocess
import sys

ROOT = Path(__file__).resolve().parent


def execute(script, *args):
    return subprocess.run([sys.executable, "-B", ROOT / script, *args], cwd=ROOT.parent,
                          text=True, capture_output=True)


def measurements(script, *args):
    result = execute(script, *args)
    result.check_returncode()
    report = json.loads(result.stdout)
    if not isinstance(report, dict) or not report:
        raise ValueError("Missing evidence")
    return report


def claim_checks():
    execute("claims/test_claims.py").check_returncode()
    report = measurements("claims/check.py")
    report["sqlite_version"] = sqlite3.sqlite_version
    return report


def confirm_mutation(result):
    expected = (r"FAIL tie\.used_kg: expected 0\.78125 kg, observed 0\.46875 kg, "
                r"error 0\.3125 kg > [0-9.e+-]+ kg")
    if result.returncode != 1 or not re.fullmatch(expected, result.stderr.strip()):
        raise ValueError("The mutation did not produce the expected first meter discrepancy")
    return {"field": "tie.used_kg", "expected_kg": 0.78125, "observed_kg": 0.46875, "loss_kg": 0.3125}


def assess(checks):
    """Report each failure independently, omitting raw local process output."""
    results = {}
    for name, run in checks.items():
        try:
            results[name] = {"status": "passed", "evidence": run()}
        except (ValueError, KeyError, TypeError, subprocess.SubprocessError, OSError) as exc:
            results[name] = {"status": "failed", "error": type(exc).__name__}
    ok = bool(results) and all(v["status"] == "passed" for v in results.values())
    return {"status": "passed" if ok else "failed", "checks": results}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prove", action="store_true", help="Require every listed Z3 answer and control")
    args = parser.parse_args()
    checks = {
        "claims": claim_checks,
        "propellant": lambda: measurements("propellant/check.py", "--json"),
        "meter_mutation": lambda: confirm_mutation(execute("propellant/check.py", "--mutant")),
    }
    if args.prove:
        # Keep native solver errors in their own process. An unexpected exit fails this step.
        checks["solver"] = lambda: measurements("solver.py", "--json")
    report = assess(checks)
    report["solver_requested"] = args.prove
    report["python"] = sys.version.split()[0]
    print(json.dumps(report, indent=2, allow_nan=False))
    return 0 if report["status"] == "passed" else 1


if __name__ == "__main__":
    sys.exit(main())
