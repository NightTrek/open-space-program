"""Run optional bounded checks and their failure controls. Pass --prove to also use Z3."""
import argparse
from functools import partial
import json
import math
from pathlib import Path
import re
import sqlite3
import subprocess
import sys

if __package__:
    from . import replays
else:
    import replays

ROOT = Path(__file__).resolve().parent
require = replays.require


def execute(script, *args):
    return subprocess.run([sys.executable, "-B", ROOT / script, *args], cwd=ROOT.parent,
                          text=True, capture_output=True)


# Optional experiments run as isolated processes. A successful exit with
# evidence for a strict subset is still incomplete.
EVIDENCE = {
    "claims/check.py": ("bounded_scheduler", "broken_protocol", "sqlite_api", "scope_matrix",
                        "migration", "guarded_release", "observations_outside_contract"),
    "propellant/check.py": ("godot", "intervals", "flights", "interval_max_error", "flight_max_error"),
    "staging/check.py": ("godot", "bounded", "traces", "controls"),
    "coast/check.py": ("godot", "hz", "scale_fraction", "reference_fraction", "circle",
                       "kick_drift_kick", "negative_control", "trials", "edge_study"),
}


def successful_fields(pairs):
    row = replays.unique(pairs)
    require(row.get("status", "passed") == "passed", "status")
    require(row.get("ok", True) is True, "ok")
    return row


def section(report, path, fields=None):
    """Only publish the named fields. Unexpected details can include local diagnostics."""
    row = report
    for key in path.split("."):
        row = row.get(key)
        require(isinstance(row, dict), path)
    if fields is not None:
        require(row.keys() == set(fields), path)
    return row


def expect(report, path, *, measured=(), **fields):
    """Compare fixed fixture results without equating booleans with counts."""
    row = section(report, path, (*fields, *measured))
    for key, expected in fields.items():
        value = row.get(key)
        require(type(value) is type(expected) and value == expected, f"{path}.{key}")


def number(value):
    # measurements() has already rejected nonfinite values at every depth.
    return type(value) in (int, float)


def errors(report, path, units, *, limits=None):
    row = section(report, path, units)
    for key in units:
        require(number(row[key]) and row[key] >= 0 and (limits is None or row[key] <= limits[key]),
                f"{path}.{key}")


def validate_claims(report):
    # Counts for the documented fixed two-worker domain, independent of the
    # implementation's choice of how many boards or commands to replay.
    expect(report, "bounded_scheduler", boards=27, states=31407, transitions=102828, blocked=20520,
           rollbacks=3192, commits=3192, rejected=15276)
    expect(report, "sqlite_api", boards=27, transitions=27 * 18, commits=84, rejected=402,
           rollbacks=84, lock_probes=168)
    expect(report, "scope_matrix", names=45, ordered_pairs=45**2, malformed=10)
    expect(report, "migration", aborted_migration=1, initial_migration=1, dirty_changes=4)
    expect(report, "guarded_release", stale_retries_refused=3, valid_releases=6)
    expect(report, "broken_protocol", reason="simultaneous ownership overlap", trace=[
        "w1 issue blue claim Hull ship", "w1 begin blue claim Hull ship", "w1 stage blue claim Hull ship",
        "w2 issue red claim Port ship/port", "w2 begin red claim Port ship/port", "w2 stage red claim Port ship/port",
        "w1 commit blue claim Hull ship", "w2 commit red claim Port ship/port"])
    # These are observations. Neither a cleared reissue nor an SQL error is required.
    outside = "observations_outside_contract"
    expect(report, outside + ".label_reuse", measured=("delayed_release_cleared_reissue",), trace=[
        "blue claim Port ship/port", "blue release Port", "blue claim Port shipyard", "blue release Port"])
    observed = section(report, outside, ("label_reuse", "attempted_legacy_writes", "legacy_write_errors"))
    require(type(observed["label_reuse"].get("delayed_release_cleared_reissue")) is bool,
            outside + ".label_reuse")
    statements = {"UPDATE OR ABORT claims SET data=data"}
    if sqlite3.sqlite_version_info >= (3, 24):
        statements.add("INSERT INTO claims SELECT * FROM claims WHERE 1 "
                       "ON CONFLICT(id) DO UPDATE SET data=excluded.data")
    attempts, failures = observed["attempted_legacy_writes"], observed["legacy_write_errors"]
    require(type(attempts) is int and attempts == len(statements) and isinstance(failures, list), outside)
    for row in failures:
        require(isinstance(row, dict) and row.keys() == {"statement", "error"}
                and isinstance(row["statement"], str) and row["statement"] in statements
                and isinstance(row["error"], str) and row["error"].strip(), outside + ".legacy_write_errors")
        statements.remove(row["statement"])
        if row["error"] != "UNIQUE constraint failed: changed_claims.id":
            row["error"] = "SQLite integrity error"


def validate_propellant(report):
    # Seven boundary cases, two five-tank orders and one two-tank order.
    for key, count in (("intervals", 7 + 3 * (2 * 3**5 + 3**2)), ("flights", 3 * 5)):
        require(type(report[key]) is int and report[key] == count, key)
    # Comparison.close uses 64 ulps of each reference scale. A summary
    # cannot exceed even the largest such allowance in its fixed fixture.
    # Five stocked tanks, longest request, both full-spool feeds.
    interval = {"kg": 5 * 3 / 8, "s": 1 / 32, "kg/s": 50 + 48}
    # Heaviest seven-part design, maximum initial fuel and cutoff horizon.
    dry = 700 + 87 + 255 + 47.4 + 117 + 93 + 304
    flight = {"kg": dry + 1200 + 1800 + 600, "s": 0.5}
    for path, scales in (("interval_max_error", interval), ("flight_max_error", flight)):
        errors(report, path, scales, limits={unit: 64 * math.ulp(value) for unit, value in scales.items()})


def validate_staging(report):
    section(report, "traces", ("five", "siblings", "powered"))
    section(report, "controls", ("drop", "copy"))
    expect(report, "bounded", through=6, trees=8477, cut_sets=259385, releases=642886)
    expect(report, "traces.five", owners=[["1"], ["4", "5"], ["2", "3"]],
           tick=0, partial_tick=0.0, onboard_kg=1425.0)
    siblings = [["54", "77", "88"], ["30", "40"], ["96", "9007199254740992"], ["19", "9007199254740993"]]
    expect(report, "traces.siblings", owners=siblings, tick=0, partial_tick=0.0, onboard_kg=1800.0)
    expect(report, "traces.powered", measured=("onboard_kg",), owners=[["1", "2"], ["3", "4"], ["5", "6"]],
           tick=63, partial_tick=0.75)
    remaining = report["traces"]["powered"].get("onboard_kg")
    require(number(remaining) and 0 < remaining < 1800, "traces.powered.onboard_kg")
    expect(report, "controls.drop", part=5, copies=0, onboard_kg=750.0, rejected=True, unchanged=True)
    expect(report, "controls.copy", part=4, copies=2, onboard_kg=1425.0, rejected=True, unchanged=True)


# The regular trials sample five solved ticks each. The transition study is
# diagnostic only, even when its observations exceed the comparison budget.
COAST_TICKS = {
    **dict.fromkeys(("circle", "near_circle"), [1, 96510, 193019, 386039, 1206372]),
    "eccentric": [1, 420266, 840532, 1681064, 5253324],
    "retrograde": [1, 244908, 489816, 979633, 3061353],
    **dict.fromkeys(("just_bound", "parabolic", "just_open", "flyby", "radial"),
                    [1, 61440, 983040, 10368000, 1057536000]),
}
EDGE_TICKS = [1, 2, 4, 8, 16, 32, 64, 120, 240, 480, 600, 720, 840, 960, 1080,
              1200, 1440, 1920, 2400, 3840, 7680, 15360, 30720, 61440, 122880,
              245760, 491520, 983040, 10368000, 1057536000]
METRICS = ("position_m", "velocity_mps", "energy_j_kg", "angular_m2_s")
PATHS = {"craft": (*METRICS, "readout_j_kg"), "map": METRICS, "reference": METRICS}
EDGE_NAMES = ("just_below", "just_above", "below_12", "below_10")
EDGE_ORDER = [(tick, source, key) for tick in EDGE_TICKS for source in ("craft", "map") for key in PATHS[source]]


def coast_trial(report, path, ticks=None):
    row = section(report, path)
    fields = {"energy_j_kg", "angular_m2_s", "max_abs"}
    if ticks is None:
        fields.update(("peak_at", "eccentricity", "exceedances"))
        if row.get("exceedances"):
            fields.add("first")
    else:
        fields.add("ticks")
    require(row.keys() == fields, path)
    angular = row.get("angular_m2_s")
    require(number(row.get("energy_j_kg")) and isinstance(angular, list)
            and len(angular) == 3 and all(map(number, angular)), path)
    section(report, path + ".max_abs", PATHS)
    for source, metrics in PATHS.items():
        errors(report, f"{path}.max_abs.{source}", metrics)
    if ticks is not None:
        require(row.get("ticks") == ticks and all(type(t) is int for t in row["ticks"]), path + ".ticks")
    return row


def edge_trial(report, name):
    path = f"edge_study.trials.{name}"
    row = coast_trial(report, path)
    require(number(row.get("eccentricity")) and 0 <= row["eccentricity"] < 1, path + ".eccentricity")
    section(report, path + ".peak_at", ("craft", "map"))
    for source in ("craft", "map"):
        peak_at = section(report, f"{path}.peak_at.{source}", PATHS[source])
        for key in PATHS[source]:
            require(type(peak_at.get(key)) is int and peak_at[key] in EDGE_TICKS, path + ".peak_at")
    count = row.get("exceedances")
    require(type(count) is int and 0 <= count <= len(EDGE_ORDER), path + ".exceedances")
    if count:
        first = section(report, path + ".first", ("field", "error", "limit"))
        # A first discrepancy at the last comparison leaves room for just one.
        eligible = EDGE_ORDER[:len(EDGE_ORDER) - count + 1]
        peaks = {f"{name}.tick{tick}.{source}.{key}": row["max_abs"][source][key]
                 for tick, source, key in eligible}
        # The adapter compares Decimal values before rounding both to binary64.
        require(isinstance(first["field"], str) and number(first["error"]) and number(first["limit"])
                and peaks.get(first["field"], -1) >= first["error"] >= first["limit"] > 0, path + ".first")


def validate_coast(report):
    require(report["negative_control"] == "circle.quarter.velocity_y expected -2048 m/s, "
            "observed 2048 m/s, absolute error 4096 m/s", "negative_control")
    require(report.get("hz") == 120 and report.get("scale_fraction") == 2**-41
            and report.get("reference_fraction") == 2**-64, "hz or comparison scales")
    section(report, "circle", ("quarter", "full"))
    # At both analytic observations the reference radius and speed are
    # constant. Use the same dimensional scales as coast/check.py limits().
    radius, speed = 2**20, 2**11
    scales = dict(position_m=radius, velocity_mps=speed, energy_j_kg=speed**2, angular_m2_s=radius * speed)
    for path in ("circle.quarter", "circle.full"):
        errors(report, path, METRICS, limits={k: v * report["scale_fraction"] for k, v in scales.items()})
    section(report, "kick_drift_kick", ("energy_change_j_kg", "witness_error"))
    errors(report, "kick_drift_kick.witness_error", METRICS, limits=dict.fromkeys(METRICS, report["scale_fraction"]))
    change = report["kick_drift_kick"].get("energy_change_j_kg")
    require(number(change) and abs(change - 81 / 5000) <= report["scale_fraction"],
            "kick_drift_kick.energy_change_j_kg")
    section(report, "trials", COAST_TICKS)
    for name, ticks in COAST_TICKS.items():
        coast_trial(report, f"trials.{name}", ticks)
    expect(report, "edge_study", measured=("trials",), enforced=False, ticks=EDGE_TICKS)
    require(all(type(t) is int for t in report["edge_study"]["ticks"]), "edge_study.ticks")
    section(report, "edge_study.trials", EDGE_NAMES)
    for name in EDGE_NAMES:
        edge_trial(report, name)


VALIDATORS = {"claims/check.py": validate_claims, "coast/check.py": validate_coast,
              "staging/check.py": validate_staging, "propellant/check.py": validate_propellant}


def measurements(script, *args):
    result = execute(script, *args)
    result.check_returncode()
    report = json.loads(result.stdout, object_pairs_hook=successful_fields)
    # Reject NaN and overflow at any depth, before labeling the check successful.
    json.dumps(report, allow_nan=False)
    if not isinstance(report, dict) or not report or any(value is None for value in report.values()):
        raise ValueError("Missing evidence")
    for key in EVIDENCE.get(script, ()):
        require(report.get(key), key)
    if script in VALIDATORS:
        require(report.keys() == set(EVIDENCE[script]), "fields")
        if "godot" in report:
            require(isinstance(report["godot"], str) and replays.GODOT_BANNER.fullmatch(report["godot"]), "godot")
        VALIDATORS[script](report)
    return report


def proofs():
    if __package__:
        from . import solver
    else:
        import solver
    evidence = measurements("solver.py", "--json")
    if evidence.keys() != solver.MODELS.keys():
        raise ValueError("Missing or unexpected model")
    for name, obligations in solver.MODELS.items():
        row = evidence[name]
        expected = {key: list(answers) for key, *answers in obligations}
        if (not isinstance(row, dict) or row.keys() != {"solver", "answers"}
                or not isinstance(row["solver"], str) or not solver.Z3_BANNER.fullmatch(row["solver"])
                or row["answers"] != expected):
            raise ValueError("Missing solver version or incorrect proof results")
    return evidence


def claim_checks():
    execute("claims/test_claims.py").check_returncode()
    report = measurements("claims/check.py")
    report["sqlite_version"] = sqlite3.sqlite_version
    return report


def confirm_mutation(result):
    expected = ("FAIL tie.used_kg: expected 0.78125 kg, observed 0.46875 kg, "
                "error 0.3125 kg > 7.11e-15 kg")
    require(result.returncode == 1 and not result.stdout and result.stderr.splitlines() == [expected],
            "tie.used_kg")
    return {"field": "tie.used_kg", "expected_kg": 0.78125, "observed_kg": 0.46875, "loss_kg": 0.3125}


def authority(lines, fault):
    model = dict(states=17, transitions=108, rejected=28, depth=4)
    summary = "Model: {states} states, {transitions} transitions, {rejected} rejected, depth {depth}"
    observations = dict(powered=12, burn=4, runway=4, separated=8, docking=11)
    require(len(lines) >= 2 and lines[0] == summary.format(**model)
            and replays.GODOT_BANNER.fullmatch(lines[1]), "authority.model")
    require([line for line in lines[2:] if line] == [f"PASS {k} {n}" for k, n in observations.items()],
            "authority.observations")
    witness = "FAIL powered / pitch=2: rejection changed owner ascent to manual"
    require(not fault.stderr and fault.stdout.splitlines() == [witness], "authority.control")
    return dict(model=model, godot=lines[1], observations=observations, control=witness)


def samples(line, template, field):
    """Keep only finite numbers in the documented positions of a text report."""
    pattern = r"(-?[0-9]+(?:\.[0-9]+)?(?:e[+-]?[0-9]+)?)".join(map(re.escape, template.split("{}")))
    match = re.fullmatch(pattern, line)
    require(match, field)
    values = list(map(float, match.groups()))
    require(all(map(math.isfinite, values)), field)
    return values


def inertia(lines, fault):
    require(len(lines) == 3 and lines[2] == "PASS 8 bench, 8 launch, 9 powered/separated/restored body readings",
            "inertia.readings")
    mass, *center = samples(lines[0], "asymmetric pad | kg {} | center m [{}, {}, {}]", "inertia.pad")
    tensor = samples(lines[1], "I xx yy zz xy xz yz kg m^2 [{}, {}, {}, {}, {}, {}]", "inertia.tensor")
    # The tilted Drum and Cask retain the same origins regardless of rotation.
    drum, cask = 520 + 5700 / 4, 1800 + 20000 * 3 / 4
    require(mass == drum + cask and min(tensor[:3]) > 0 and all(tensor[3:]), "inertia.asymmetric")
    for actual, a, b in zip(center, (-0.75, 2.25, 1.5), (1.25, -3.25, -1), strict=True):
        require(abs(actual - (drum*a + cask*b) / mass) <= 64 * math.ulp(max(abs(a), abs(b))),
                "inertia.center")
    # Omitting the Drum's parallel-axis contribution changes Ixx by this
    # amount. Use the existing trace-scaled allowance, not a golden rotation.
    shift = drum * ((2.25 - center[1])**2 + (1.5 - center[2])**2)
    trace = math.fsum(tensor[:3])
    require(not fault.stdout and len(fault.stderr.splitlines()) == 1, "inertia.control")
    expected, observed, tolerance = samples(fault.stderr.splitlines()[0],
        "FAIL asymmetric.bench.Ixx expected {}, observed {}, tolerance {}", "inertia.control")
    require(abs(observed - tensor[0]) <= 64 * math.ulp(trace)
            and abs(observed - expected - shift) <= 64 * math.ulp(trace)
            and tolerance == float(f"{64 * math.ulp(trace - shift):.3g}"), "inertia.control.Ixx")
    return dict(bench=8, launch=8, powered_separated_restored=9, mass_kg=mass, center_m=center,
                tensor_kg_m2=tensor, control=dict(expected_Ixx=expected, observed_Ixx=observed))


def wheels(lines, reaction, drive):
    require(len(lines) == 18 and replays.GODOT_BANNER.fullmatch(lines[0])
            and lines[-1] == "PASS wheels", "wheels.coverage")
    rows = iter(lines[1:-1])
    axial = {}
    for name in ("free", "jets", "disabled"):
        for tick in (1, 2, 3):
            label = f"{name}.tick{tick}"
            rotor, external, error, endpoint = samples(next(rows), label +
                " rotor x {}, external {}, balance error {}, endpoint minus external {} N m s", label)
            charged = 48 if tick == 1 else 48 - 14.5 / 64
            require(rotor == (0 if name == "disabled" else charged)
                    and external == (190 / 64 if name == "jets" else 0) and error >= 0, label)
            axial[label] = dict(rotor_nms=rotor, external_nms=external, balance_error_nms=error,
                                endpoint_minus_external_nms=endpoint)
    x, y, z, error = samples(next(rows), "oblique rotor ({}, {}, {}), balance error {} N m s", "wheels.oblique")
    require(x > 0 > y and z > 0 and error >= 0, "wheels.oblique")
    split = samples(next(rows), "split balance error {}, worst following tick {} N m s", "wheels.split")
    require(min(split) >= 0, "wheels.split")
    mixed = {}
    for hz in (64, 128, 256):
        peak, drift = samples(next(rows), f"mixed {hz} Hz, " +
                              "peak component per tick {}, endpoint L1 drift {} N m s", "wheels.mixed")
        require(min(peak, drift) >= 0, "wheels.mixed")
        mixed[hz] = dict(peak_nms=peak, drift_nms=drift)
        if hz > 64:
            gap, = samples(next(rows), f"pose {hz//2}/{hz} Hz gap " + "{} rad", "wheels.pose")
            require(gap >= 0, "wheels.pose")
            mixed[hz]["gap_rad"] = gap
    controls = {
        "reaction": "FAIL free.tick1.balance_nms expected (47.88671875, 0.0, 0.0), "
                    "observed (48.11328125, 0.0, 0.0), error 0.2265625, bound 1.91545e-13",
        "drive": "FAIL free.tick1.rotor_nms expected (48.0, 0.0, 0.0), "
                 "observed (47.66015625, 0.0, 0.0), error 0.33984375, bound 0",
    }
    for name, fault in (("reaction", reaction), ("drive", drive)):
        require(fault.stdout.splitlines() == [lines[0]] and fault.stderr.splitlines() == [controls[name]],
                f"wheels.control.{name}")
    return dict(godot=lines[0], axial=axial, oblique_rotor_nms=[x, y, z], oblique_error_nms=error,
                split_error_nms=split[0], following_error_nms=split[1], mixed=mixed, controls=controls)


# The standalone flight checkers report text, not JSON. Describe each
# invocation once for both the command listing and the actual subprocesses.
FLIGHT_TRIALS = {
    "authority": (authority, (("--mutant",),)),
    "inertia": (inertia, (("--drop-axis",),)),
    "wheels": (wheels, (("--mutant", "reaction"), ("--mutant", "drive"))),
}


def flight_commands(name):
    _, controls = FLIGHT_TRIALS[name]
    return [(f"{name}/check.py", *args) for args in ((), *controls)]


def flight_trial(name):
    validate, _ = FLIGHT_TRIALS[name]
    normal, *controls = flight_commands(name)
    clean = execute(*normal)
    clean.check_returncode()
    require(not clean.stderr, f"{name}.stderr")
    faults = [execute(*args) for args in controls]
    require(all(f.returncode == 1 for f in faults), f"{name}.control.exit_code")
    return validate(clean.stdout.splitlines(), *faults)


def commands(name):
    """Local reproductions with no process output or checkout-specific paths."""
    if name in replays.COMMANDS:
        return ["python3 -B verification/" + " ".join(args) for args in replays.COMMANDS[name]]
    if name in FLIGHT_TRIALS:
        return ["python3 -B verification/" + " ".join(args) for args in flight_commands(name)]
    scripts = {
        "claims": ["claims/test_claims.py", "claims/check.py"],
        "meter_mutation": ["propellant/check.py --json --mutant"],
        "solver": ["solver.py --json"],
    }.get(name, [f"{name}/check.py --json"])
    return [f"python3 -B verification/{script}" for script in scripts]


def assess(checks):
    """Report each failure independently, omitting raw local process output."""
    results = {}
    for name, run in checks.items():
        try:
            results[name] = {"status": "passed", "evidence": run()}
        except (ValueError, KeyError, TypeError, ArithmeticError, RecursionError,
                subprocess.SubprocessError, OSError) as exc:
            results[name] = {"status": "failed", "error": type(exc).__name__, "commands": commands(name)}
            if isinstance(exc, replays.InvalidEvidence):
                results[name]["field"] = str(exc)
            if isinstance(exc, subprocess.CalledProcessError):
                results[name]["exit_code"] = exc.returncode
    ok = bool(results) and all(v["status"] == "passed" for v in results.values())
    return {"status": "passed" if ok else "failed", "checks": results}


def main(argv=None):
    checks = {
        "claims": claim_checks,
        "coast": lambda: measurements("coast/check.py", "--json"),
        "staging": lambda: measurements("staging/check.py", "--json"),
        "propellant": lambda: measurements("propellant/check.py", "--json"),
        "meter_mutation": lambda: confirm_mutation(execute("propellant/check.py", "--json", "--mutant")),
    }
    checks.update({name: partial(flight_trial, name) for name in FLIGHT_TRIALS})
    defaults = set(checks)
    checks.update({name: partial(replays.replay, name, execute) for name in replays.COMMANDS})
    checks["solver"] = proofs
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prove", action="store_true", help="Also require every listed Z3 answer and control")
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--only", action="append", choices=checks, help="Run a named check. Repeat to combine.")
    selection.add_argument("--all", action="store_true", help="Run every local replay and control. Add --prove for Z3.")
    parser.add_argument("--list", action="store_true", help="List checks and local commands without running them")
    args = parser.parse_args(argv)
    if args.only:
        selected = set(args.only)
    elif args.all:
        selected = set(checks) - {"solver"}
    elif args.list:
        selected = set(checks)
    else:
        selected = defaults
    if args.prove:
        selected.add("solver")
    chosen = {name: fn for name, fn in checks.items() if name in selected}
    if args.list:
        for name in chosen:
            for command in commands(name):
                print(name, command, sep="\t")
        return 0
    report = assess(chosen)
    report["solver_requested"] = "solver" in chosen
    report["python"] = sys.version.split()[0]
    print(json.dumps(report, indent=2, allow_nan=False))
    return 0 if report["status"] == "passed" else 1


if __name__ == "__main__":
    sys.exit(main())
