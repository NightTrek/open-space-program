"""Measure absolute coast errors against an independent Cartesian integration."""
import argparse
from decimal import Decimal as D, localcontext
import json
import math
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile

import reference as ref

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
LONG = [1, 61440, 983040, 10368000, 1057536000]
R, V = ref.RADIUS, ref.SPEED
ROUND = [1, 96510, 193019, 386039, 1206372]
TRIALS = {
    # Map classification, primary-relative p and v, solved ticks at 120 Hz.
    "circle": ("Circular", (0, R, 0), (0, 0, -V), ROUND),
    "near_circle": ("Ellipse", (0, R, 0), (0, 0, -V * (1 + 2 ** -23)), ROUND),
    "eccentric": ("Ellipse", (0, R, 0), (0, -512, -2560), [1, 420266, 840532, 1681064, 5253324]),
    "retrograde": ("Ellipse", (786432, R, 0), (-1024, 1024, 1536), [1, 244908, 489816, 979633, 3061353]),
    "just_bound": ("Ellipse", (0, 2 * R, 0), (0, 0, -V + 2 ** -20), LONG),
    "parabolic": ("Parabola", (0, 2 * R, 0), (0, 0, -V), LONG),
    "just_open": ("Hyperbola", (0, 2 * R, 0), (0, 0, -V - 2 ** -20), LONG),
    "flyby": ("Hyperbola", (0, 2 * R, 0), (768, -1024, -1600), LONG),
    "radial": ("Parabola", (0, 2 * R, 0), (0, V, 0), LONG),
}
# A separate diagnostic around the elliptic to universal transition.
# Freeze the initial velocities independently of the game's current switch.
EDGE_TICKS = [1, 2, 4, 8, 16, 32, 64, 120, 240, 480, 600, 720, 840, 960, 1080,
              1200, 1440, 1920, 2400, 3840, 7680, 15360, 30720, 61440, 122880,
              245760, 491520, 983040, 10368000, 1057536000]
EDGES = {name: ("Ellipse", (0, R, 0), (0, 0, -V * math.sqrt(2 - d)), EDGE_TICKS)
         for name, d in (("just_below", 2 ** -13 + 2 ** -24), ("just_above", 2 ** -13 - 2 ** -24),
                         ("below_12", 2 ** -12), ("below_10", 2 ** -10))}
# Diagnostic budgets at physical scales, independent of the value of
# a cancelling invariant. See README for the distinction from a bound.
BUDGET = D(2 ** -41)
AGREEMENT = D(2 ** -64)


def bits(vector):
    return [struct.pack("<d", x).hex() for x in vector]


def number(word):
    if not isinstance(word, str) or len(word) != 16:
        raise ValueError("Expected one binary64 measurement")
    value = D(struct.unpack("<d", bytes.fromhex(word))[0])
    if not value.is_finite():
        raise ValueError("Non-finite measurement")
    return value


def state(row):
    if not isinstance(row, dict) or set(row) != {"p", "v"}:
        raise ValueError("Expected position and velocity")
    if any(not isinstance(a, list) or len(a) != 3 for a in row.values()):
        raise ValueError("Expected three components per vector")
    return [number(x) for x in row["p"]], [number(x) for x in row["v"]]


def observe(godot, mutant):
    engine = shutil.which(godot)
    if not engine:
        raise ValueError("Supply the Godot editor via GODOT or --godot.")
    inputs = {name: dict(p=bits(p), v=bits(v), ticks=ticks)
              for name, (_, p, v, ticks) in (TRIALS | EDGES).items()}
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        for script in (PROJECT / "core").rglob("*.gd"):
            dest = root / script.relative_to(PROJECT)
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(script, dest)
        (root / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        shutil.copyfile(HERE / "observe.gd", root / "observe.gd")
        request = dict(mu=ref.MU, radius_m=R // 2, hz=ref.HZ, trials=inputs)
        (root / "inputs.json").write_text(json.dumps(request, allow_nan=False), encoding="utf-8")
        env = os.environ.copy()
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"):
            env[key] = str(root / key)
        cmd = [str(Path(engine).resolve()), "--headless", "--quit", "-s", "observe.gd"]
        if mutant:
            source = root / "core/rigid/orbit.gd"
            contents = source.read_text(encoding="utf-8")
            old = "return [p1, F.add(F.scale(p, df), v, dg)]"
            broken = "return [p1, F.scale(F.add(F.scale(p, df), v, dg), -1.0)]"
            if contents.count(old) != 1:
                raise ValueError("Expected one Orbit.ellipse velocity return")
            source.write_text(contents.replace(old, broken), encoding="utf-8")
            cmd += ["--", "turns"]
        run = subprocess.run(cmd, cwd=root, env=env, text=True, stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT)
        output = root / "observations.json"
        if run.returncode or "ERROR:" in run.stdout or not output.is_file():
            raise ValueError("Godot coast observation failed\n" + run.stdout)
        version = next((line for line in run.stdout.splitlines() if line.startswith("Godot Engine v")), None)
        if not version:
            raise ValueError("Missing Godot version")
        return version.partition(" - ")[0], json.loads(output.read_text(encoding="utf-8"))


def limits(initial, expected):
    p, v = initial
    r0, v0 = ref.norm(p), ref.norm(v)
    energy = max(D(ref.MU) / r0, ref.dot(v, v) / 2)
    return dict(position_m=max(r0, ref.norm(expected[0])), velocity_mps=max(v0, ref.norm(expected[1])),
                energy_j_kg=energy, readout_j_kg=energy, angular_m2_s=r0 * v0)


def compare(label, observed, expected, initial, peaks, budget, readout=None, record=None):
    e0, h0 = ref.invariants(*initial)
    e, h = ref.invariants(*observed)
    errors = dict(position_m=ref.distance(observed[0], expected[0]),
                  velocity_mps=ref.distance(observed[1], expected[1]),
                  energy_j_kg=abs(e - e0), angular_m2_s=ref.distance(h, h0))
    if readout is not None:
        errors["readout_j_kg"] = abs(readout - e0)
    scales = limits(initial, expected)
    for field, error in errors.items():
        limit = budget * scales[field]
        new_peak = float(error) > peaks.get(field, -1)
        if record:
            record(field, error, limit, new_peak)
        elif error > limit:
            raise ValueError(f"{label}.{field} absolute error {error:.12g} exceeds {limit:.12g}")
        if new_peak:
            peaks[field] = float(error)


def edge_recorder(study, name, tick, path):
    """Keep measurement failures visible. Only --edge uses them to set the exit status."""
    def record(field, error, limit, new_peak):
        if new_peak:
            study["peak_at"][path][field] = tick
        if error > limit:
            study["exceedances"] += 1
            study.setdefault("first", dict(field=f"{name}.tick{tick}.{path}.{field}",
                                           error=float(error), limit=float(limit)))
    return record


def turns(rows, invert=False):
    if not isinstance(rows, list) or len(rows) != 2:
        raise ValueError("Expected quarter and full turn observations")
    initial = ([D(0), D(R), D(0)], [D(0), D(0), D(-V)])
    quarter = ([D(0), D(0), D(-R)], [D(0), D(-V), D(0)])
    result = {}
    for name, row, expected in zip(("quarter", "full"), rows, (quarter, initial)):
        measured = state(row)
        if invert:
            measured = measured[0], [u.copy_negate() for u in measured[1]]
        error = abs(measured[1][1] - expected[1][1])
        if error > BUDGET * V:
            raise VelocityMismatch(f"circle.{name}.velocity_y expected {expected[1][1]} m/s, "
                                   f"observed {measured[1][1]} m/s, absolute error {error} m/s")
        result[name] = {}
        compare("circle." + name, measured, expected, initial, result[name], BUDGET)
    return result


def trace(name, case, raw, edge=False):
    kind, p, v, ticks = case
    measured_ticks = [sample["tick"] for sample in raw["samples"]]
    if raw["kind"] != kind or measured_ticks != ticks or any(type(t) is not int for t in measured_ticks):
        raise ValueError(f"{name} unexpected classification or solved tick")
    initial = list(map(D, p)), list(map(D, v))
    e0, h0 = ref.invariants(*initial)
    peaks = {"craft": {}, "map": {}, "reference": {}}
    study = dict(exceedances=0, peak_at={"craft": {}, "map": {}}) if edge else None
    coarse = ref.integrate(initial, ticks, 26, 12)
    fine = ref.integrate(initial, ticks, 32, 16)
    for row, check, target in zip(raw["samples"], coarse, fine, strict=True):
        at = f"{name}.tick{row['tick']}"
        compare(at + ".reference", target, check, initial, peaks["reference"], AGREEMENT)
        for path in ("craft", "map"):
            record = edge_recorder(study, name, row["tick"], path) if edge else None
            readout = number(row["energy"]) if path == "craft" else None
            compare(at + "." + path, state(row[path]), target, initial, peaks[path], BUDGET, readout, record)
    result = dict(energy_j_kg=float(e0), angular_m2_s=list(map(float, h0)), max_abs=peaks)
    if edge:
        e_squared = 1 + 2 * e0 * ref.dot(h0, h0) / ref.MU ** 2
        result.update(study, eccentricity=float(e_squared.sqrt()))
    else:
        result["ticks"] = ticks
    return result


def finite_step(row):
    """Compare with the exact one-step witness in invariants.smt2."""
    p, v = state(row)
    expected_p = [D(1) / 2, D(2) / 3, 0]
    expected_v = [D(-233) / 250, D(34) / 375, 0]
    e, h = ref.invariants(p, v, mu=1)
    change = e + D(7) / 9
    errors = dict(position_m=ref.distance(p, expected_p), velocity_mps=ref.distance(v, expected_v),
                  energy_j_kg=abs(change - D(81) / 5000), angular_m2_s=ref.distance(h, [0, 0, D(2) / 3]))
    for field, error in errors.items():
        if error > BUDGET:
            raise ValueError(f"kick_drift_kick.{field} absolute error {error:.12g} exceeds {BUDGET:.12g}")
    return dict(energy_change_j_kg=float(change), witness_error={k: float(v) for k, v in errors.items()})


class VelocityMismatch(ValueError):
    """A completed measurement contradicted a signed velocity prediction."""


SIGN_WITNESS = "circle.quarter.velocity_y expected -2048 m/s, observed 2048 m/s, absolute error 4096 m/s"


def negative_control(godot):
    version, output = observe(godot, True)
    if not isinstance(output, dict) or set(output) != {"turns"}:
        raise ValueError("Malformed sign control")
    # Require two complete observations that pass after undoing the mutation.
    turns(output["turns"], invert=True)
    try:
        turns(output["turns"])
    except VelocityMismatch as error:
        if str(error) != SIGN_WITNESS:
            raise
        return version, str(error)
    raise ValueError("Velocity reversal went undetected")


def measure(godot, strict_edge):
    version, output = observe(godot, False)
    if not isinstance(output, dict) or set(output) != {"turns", "step", "trials"}:
        raise ValueError("Missing or unexpected observation groups")
    if set(output["trials"]) != (TRIALS.keys() | EDGES.keys()):
        raise ValueError("Unexpected coverage")
    analytic = turns(output["turns"])
    step = finite_step(output["step"])
    control_version, witness = negative_control(godot)
    if version != control_version:
        raise ValueError("Inconsistent Godot versions")
    trials = {key: trace(key, case, output["trials"][key]) for key, case in TRIALS.items()}
    edge = {key: trace(key, case, output["trials"][key], edge=True) for key, case in EDGES.items()}
    return dict(godot=version, hz=ref.HZ, scale_fraction=float(BUDGET), reference_fraction=float(AGREEMENT),
                circle=analytic, kick_drift_kick=step, negative_control=witness, trials=trials,
                edge_study=dict(enforced=strict_edge, ticks=EDGE_TICKS, trials=edge))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    parser.add_argument("--json", action="store_true", help="Print compact JSON")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--mutant", action="store_true", help="Run the velocity reversal alone. Expected exit 1.")
    mode.add_argument("--edge", action="store_true", help="Apply diagnostic budgets to the solver transition study")
    args = parser.parse_args()
    with localcontext() as context:
        context.prec = 56
        if args.mutant:
            _, witness = negative_control(args.godot)
            print(f"FAIL {witness}", file=sys.stderr)
            return 1
        report = measure(args.godot, args.edge)
    print(json.dumps(report, indent=None if args.json else 2, allow_nan=False))
    if args.edge:
        for trial in report["edge_study"]["trials"].values():
            if "first" in trial:
                first = trial["first"]
                print(f"FAIL {first['field']} absolute error {first['error']:.12g} "
                      f"exceeds {first['limit']:.12g}", file=sys.stderr)
                return 1
    return 0


def cli():
    try:
        return main()
    except (ValueError, KeyError, TypeError, OSError, ArithmeticError, struct.error) as error:
        print(f"ERROR {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(cli())
