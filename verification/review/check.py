"""Compare the intake kernel with the finite model. Optional proofs use local Z3."""
import argparse
from dataclasses import asdict, replace
import json
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.review_evidence import state
from verification import solver
from verification.review import model

OBLIGATIONS = solver.MODELS[solver.REVIEW]
ORIGINAL = state.Intake("a" * 40, "b" * 40, "c" * 40, "first")
KEYS = (ORIGINAL, replace(ORIGINAL, attempt="second"),
        state.Intake("d" * 40, "e" * 40, "f" * 40, "third"), replace(ORIGINAL, attempt="fourth"))


class Difference(Exception):
    def __init__(self, trace, expected, observed):
        self.details = dict(trace=trace, expected=expected._asdict(), observed=asdict(observed))


def matches(fields, verdict):
    """Python equality alone treats True as a count of one and False as zero."""
    expected = verdict._asdict()
    return fields == expected and all(type(fields[k]) is type(v) for k, v in expected.items())


def check_identities():
    """Isolate each identity field. Scheduler replacements always change the attempt."""
    probes = 0
    for width in (40, 64):
        key = state.Intake("a" * width, "b" * width, "c" * width, "first")
        for field in ("base", "head", "tree", "attempt"):
            other = replace(key, **{field: "second" if field == "attempt" else "d" * width})
            for mode in model.MODES:
                rows = [state.Receipt(other if m == mode else key, m, True) for m in model.MODES]
                expected = model.Verdict(False, (mode,), (), (), 1, 0)
                observed = state.decide(key, rows)
                if not matches(vars(observed), expected):
                    trace = (f"{width}-digit IDs, three passes, only {mode} differs in {field}",)
                    raise Difference(trace, expected, observed)
                probes += 1
    return probes


def compare(run, bundle, expected, trace, *, ignore_attempt=False):
    key = KEYS[run]
    receipts = []
    for event in bundle:
        if event is None:
            receipts.append(state.Receipt(ORIGINAL, "headless", 1))  # number in a Boolean field
            continue
        intake = KEYS[event.source]
        if ignore_attempt:
            intake = replace(intake, attempt=key.attempt)
        receipts.append(state.Receipt(intake, event.mode, event.passed))
    observed = state.decide(key, receipts)
    if observed.complete is not expected.complete or (
            not ignore_attempt and not matches(vars(observed), expected)):
        raise Difference(trace, expected, observed)


def control():
    """Only credit the specific false positive. A diagnostic mismatch is insufficient."""
    try:
        model.explore(lambda *args: compare(*args, ignore_attempt=True))
    except Difference as error:
        witness = error.details
        if (witness["trace"] == ("replace original with retry and keep bundle",
                                 "retry headless pass", "retry rendered pass",
                                 "original production-self-test pass")
                and matches(witness["expected"], model.Verdict(False, ("production-self-test",), (), (), 1, 0))
                and matches(witness["observed"], model.Verdict(True, (), (), (), 0, 0))):
            return witness
        raise
    raise ValueError("The mutation produced no false positive")


def prove():
    path = solver.ROOT / solver.REVIEW
    version, output = solver.solve(argparse.Namespace(z3=None, library=None), path)
    if not isinstance(version, str) or not version.strip():
        raise ValueError("Missing solver version")
    return dict(solver=version, answers=solver.check(output, OBLIGATIONS))


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true", help="Print structured evidence")
    parser.add_argument("--prove", action="store_true", help="Require every Z3 answer and control")
    parser.add_argument("--mutant", action="store_true", help="Omit attempt matching and expose the failure")
    args = parser.parse_args(argv)
    report = dict(solver_requested=args.prove)
    try:
        if args.prove:
            report["proof"] = prove()
        report["exploration"] = model.explore(compare)
        probes = check_identities()
        report["attempt_control"] = control()
        status = 1 if args.mutant else 0
    except Difference as error:
        report["difference"] = error.details
        status = 2
    except (AttributeError, OSError, subprocess.SubprocessError, ValueError) as error:
        # A local subprocess exception can include the executable and checkout paths.
        if args.json and not isinstance(error, solver.SolverError):
            report["error"] = type(error).__name__
        else:
            report["error"] = str(error)
        status = 2
    report["status"] = "failed" if status else "passed"
    if args.json:
        print(json.dumps(report, indent=2))
    elif status:
        if status == 1:
            print("FAIL mixed attempts appeared complete",
                  *report["attempt_control"]["trace"], sep="\n", file=sys.stderr)
        else:
            print("FAIL", report.get("error", report.get("difference")), file=sys.stderr)
    else:
        result = report["exploration"]
        print("PASS", result["states"], "states and", result["transitions"], "transitions")
        print("PASS", probes, "single-field identity mismatches detected")
        print("PASS detected the late self-test from an earlier attempt")
        if args.prove:
            print(report["proof"]["solver"])
            for name, answers in report["proof"]["answers"].items():
                print("PASS", name, *answers)
    return status


if __name__ == "__main__":
    sys.exit(main())
