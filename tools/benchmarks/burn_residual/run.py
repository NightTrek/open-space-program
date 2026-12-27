"""Measure a scheduled Pearl burn beside the coast from the same save."""
import argparse
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
HZ = 120
NODE = 30 * HZ
END = 40 * HZ
RADIUS = 1_800_000
MU = 2.4e13
SPEED = math.sqrt(MU / RADIUS)
EXHAUST = 3650
REQUESTS = {
    "prograde": (12, 0, 0),
    "radial": (0, 12, 0),
    "inclined": (9.6, 0, 7.2),
    "interrupted": (12, 0, 0),
    "shortfall": (120, 0, 0),
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def observe(godot):
    engine = shutil.which(godot)
    require(engine, "Set GODOT to the standard Godot editor executable")
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        for script in [*ROOT.joinpath("core").rglob("*.gd"), ROOT / "tests/maneuvers.gd"]:
            dest = root / script.relative_to(ROOT)
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(script, dest)
        (root / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        shutil.copyfile(HERE / "observe.gd", root / "observe.gd")
        env = os.environ.copy()
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"):
            env[key] = str(root / key)
        run = subprocess.run([str(Path(engine).resolve()), "--headless", "--quit", "-s", "observe.gd"],
                             cwd=root, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        lines = run.stdout.splitlines()
        rows = [s.removeprefix("BURNS ") for s in lines if s.startswith("BURNS ")]
        if run.returncode or "ERROR:" in run.stdout or len(rows) != 1:
            raise ValueError("Observation failed\n" + "\n".join(s for s in lines if not s.startswith("BURNS ")))
        data = json.loads(rows[0])
        data["engine"] = next(s.partition(" - ")[0] for s in lines if s.startswith("Godot Engine v"))
        return data


def unit(a):
    length = math.hypot(*a)
    return [x / length for x in a]


def cross(a, b):
    x, y, z = a
    u, v, w = b
    return y * w - z * v, z * u - x * w, x * v - y * u


def local(v, at):
    p = at["position_m"]
    radial = unit(p)
    normal = unit(cross(p, at["velocity_mps"]))
    forward = unit(cross(normal, radial))
    return [math.fsum(x * y for x, y in zip(axis, v, strict=True)) for axis in (forward, radial, normal)]


def subtract(a, b):
    return [x - y for x, y in zip(a, b, strict=True)]


def circular(coast):
    """Zero thrust limit, independently rotating the initial Y/Z plane."""
    theta = coast["tick"] / HZ * SPEED / RADIUS
    p = [0, RADIUS * math.cos(theta), -RADIUS * math.sin(theta)]
    v = [0, -SPEED * math.sin(theta), -SPEED * math.cos(theta)]
    return math.dist(p, coast["position_m"]), math.dist(v, coast["velocity_mps"])


def check_meter(label, row, initial):
    """Check each intermediate debit, even if the final receipt is correct."""
    burn = row["burn"]
    # Tank stock has physical endpoints. The running meter sums small floats.
    debit = initial["fuel_kg"] - burn["fuel_kg"]
    mass = initial["mass_kg"]
    require(0 <= debit <= initial["fuel_kg"] and all(abs(value - debit) <= 1e-9 for value in
            (burn["burned_kg"], mass - burn["mass_kg"],
             burn["impulse_ns"] / EXHAUST)), label + " propellant or impulse ledger")
    # Express the ledger's 1e-9 kg uncertainty in m/s at the remaining mass.
    # The single Wren delivers all thrust in vacuum. Turning can reduce
    # the magnitude of the vector sum, but cannot increase it.
    ideal = -EXHAUST * math.log1p(-debit / mass)
    allowance = EXHAUST * 1e-9 / (mass - debit)
    require(abs(row["spent_mps"] - ideal) <= allowance, label + " integrated exhaust")
    require(math.hypot(*row["delta_mps"]) <= row["spent_mps"] + allowance,
            label + " vector exceeds total delivery")


def track(name, case, initial):
    indexed = {}
    for row in case["samples"]:
        burn, coast = row["burn"], row["coast"]
        tick = burn["tick"]
        label = f"{name}.tick[{tick}]"
        require(tick == coast["tick"] and burn["hz"] == coast["hz"] == HZ
                and burn["phase"] == coast["phase"] == 0, label + " unmatched solved times")
        require(tick > max(indexed, default=-1), label + " duplicate or unordered sample")
        indexed[tick] = row
        ep, ev = circular(coast)
        require(ep <= 64 * math.ulp(RADIUS) and ev <= 64 * math.ulp(SPEED),
                f"{label} circular coast discrepancy {ep} m, {ev} m/s")
        require(coast["burned_kg"] == coast["impulse_ns"] == 0 and coast["fuel_kg"] == 18,
                label + " powered coast")
        check_meter(label, row, initial)
        row["coast_error"] = {"position_m": ep, "velocity_mps": ev}
        if tick >= NODE:
            here = indexed[NODE]
            net = subtract(burn["velocity_mps"], here["burn"]["velocity_mps"])
            free = subtract(coast["velocity_mps"], here["coast"]["velocity_mps"])
            matched = subtract(net, free)
            row.update(net_mps=net, coast_change_mps=free, matched_mps=matched,
                       matched_minus_engine_mps=subtract(matched, row["delta_mps"]))
    cutoff = round(case["rehearsal"]["receipt"]["ended_s"] * HZ)
    require(set(indexed) == {0, NODE, NODE+1, NODE+15, NODE+30, NODE+60, NODE+120, NODE+240, cutoff, END},
            name + " incomplete or unexpected sample grid")
    require(indexed[0]["burn"] == indexed[0]["coast"] == initial, name + " changed start")
    require(indexed[NODE]["burn"]["burned_kg"] == 0 and max(indexed) == END,
            name + " wrong ignition or horizon")
    return indexed


def check_fork(name, case, rows):
    action = case["action"]
    if name not in ("prograde", "interrupted"):
        require(not action, name + " unexpected intervention")
        return
    tick = NODE + 30
    before = action["before"]
    require(before["tick"] == action["tick"] == tick and before["thrust_n"] > 0
            and before["burned_kg"] > 0, name + " missing powered checkpoint")
    if name == "prograde":
        require(action["kind"] == "restore" and before == rows[tick]["burn"]
                and action["matched_ticks"] == [t for t in rows if t >= tick], "Incomplete replay")
    else:
        require(action["kind"] == "cancel" and case["receipt"]["ended_s"] == tick / HZ
                and all(row["burn"]["throttle"] == row["burn"]["thrust_n"] == 0
                        and row["burn"]["fuel_kg"] == before["fuel_kg"]
                        for t, row in rows.items() if t >= tick), "Interruption did not keep cutoff")


def study(name, case, reverse, initial, accuracy):
    rows = track(name, case, initial)
    receipt = case["receipt"]
    command = REQUESTS[name]
    start = rows[NODE]["burn"]
    target = local(receipt["target_mps"], start)
    for axis, actual, expected in zip(("forward", "outward", "normal"), target, command):
        if reverse and axis == "forward":
            expected = -expected
        require(abs(actual - expected) <= 64 * math.ulp(math.hypot(*command)),
                f"{name}.tick[{NODE}].target.{axis}_mps expected {expected}, observed {actual!r}")

    check_fork(name, case, rows)
    stop = round(receipt["ended_s"] * HZ)
    end = rows[END]["burn"]
    outcome = {"interrupted": "Interrupted", "shortfall": "No usable thrust"}.get(name, "Maneuver complete")
    require(receipt["outcome"] == outcome and receipt["started_s"] == receipt["epoch_s"] == NODE / HZ
            and receipt["ended_s"] == stop / HZ and NODE < stop < END, name + " outcome or timing")
    require(rows[stop]["delta_mps"] == receipt["delta_mps"] == rows[END]["delta_mps"]
            and end["throttle"] == end["thrust_n"] == 0, name + " delivered impulse or cutoff")
    actual = local(receipt["delta_mps"], start)
    matched = local(rows[stop]["matched_mps"], start)
    require(all(x * y > 0 and z * y > 0 for x, y, z in zip(actual, command, matched) if y),
            name + " reversed delivery or trajectory")
    error = math.dist(command, actual)
    require((error <= accuracy) == (outcome == "Maneuver complete"), name + " residual disagrees with outcome")

    forecast, plan = case["rehearsal"], case["estimate"]
    require(forecast["end"]["epoch_s"] == plan["end"]["epoch_s"] == END / HZ, name + " forecast epoch")
    if name != "interrupted":
        require(forecast["receipt"] == receipt and forecast["fuel_kg"] == end["burned_kg"]
                and forecast["impulse_ns"] == end["impulse_ns"]
                and all(forecast["end"][k] == end[k] for k in ("position_m", "velocity_mps")),
                name + " finite rehearsal differs from execution")
    if name == "shortfall":
        depleted, = [e["epoch_s"] for e in case["events"] if e["kind"] == "Fuel depleted"]
        require(end["fuel_kg"] == 0 and NODE / HZ < depleted <= receipt["ended_s"]
                and plan["fuel_kg"] > initial["fuel_kg"], "Missing physical shortfall")

    # The single Wren runs in vacuum. Compare stock, mass, receipt, engine
    # meter and gross impulse against its independent 3650 m/s exhaust rating.
    debit = initial["fuel_kg"] - end["fuel_kg"]
    mass = initial["mass_kg"]
    ideal_fuel = -mass * math.expm1(-math.hypot(*command) / EXHAUST)
    require(abs(ideal_fuel - plan["fuel_kg"]) <= 1e-9, name + " impulsive fuel estimate")
    require(debit > 0 and all(abs(x - debit) <= 1e-9 for x in
            (mass - end["mass_kg"], receipt["used_kg"], end["burned_kg"], end["impulse_ns"] / EXHAUST)),
            name + " propellant or impulse ledger")
    return {"close_tick": stop, "debit_kg": debit, "fixed_mass_mps": end["impulse_ns"] / mass,
            "ideal_rocket_mps": -EXHAUST * math.log1p(-debit / mass), "engine_frn_mps": actual,
            "matched_frn_mps": matched,
            "remaining_frn_mps": subtract(command, actual),
            "position_minus_plan_m": subtract(end["position_m"], plan["end"]["position_m"]),
            "velocity_minus_plan_mps": subtract(end["velocity_mps"], plan["end"]["velocity_mps"])}


def summarize(data):
    print(data["engine"], "| Pearl | Vela inertial | target F/R/N at 30 s | plan comparison at 40 s")
    print("case         F/R/N m/s    close s  used kg     J N s  engine     net  matched   left   plan gap m")
    for name, order in REQUESTS.items():
        case = data["cases"][name]
        r, metric = case["receipt"], case["comparison"]
        stop = next(row for row in case["samples"] if row["burn"]["tick"] == metric["close_tick"])
        print(f"{name:12} {'/'.join(map(str, order)):11} {r['ended_s']:8.4f} {metric['debit_kg']:8.4f}"
              f" {stop['burn']['impulse_ns']:9.2f} {r['achieved_mps']:7.3f} {math.hypot(*stop['net_mps']):7.3f}"
              f" {math.hypot(*stop['matched_mps']):8.3f} {r['left_mps']:7.3f}"
              f" {math.hypot(*metric['position_minus_plan_m']):10.3f}  {r['outcome']}")
    print("Engine, net, matched and left are vector magnitudes in m/s at receipt close.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    parser.add_argument("--reverse-sign", action="store_true", help="reverse expected prograde sign (expect failure)")
    parser.add_argument("--json", action="store_true", help="emit the full observation and residuals")
    args = parser.parse_args()
    try:
        data = observe(args.godot)
        require(data["cases"].keys() == REQUESTS.keys() and data["name"] == "Pearl"
                and data["mu_m3_s2"] == MU, "Missing or unexpected flight data")
        initial = data["cases"]["prograde"]["samples"][0]["burn"]
        for name in REQUESTS:
            case = data["cases"][name]
            case["comparison"] = study(name, case, args.reverse_sign, initial, data["accuracy_mps"])
        require(data["cases"]["prograde"]["rehearsal"] == data["cases"]["interrupted"]["rehearsal"],
                "Manual trial did not start from the same forecast")
        if args.json:
            print(json.dumps(data, indent=2, allow_nan=False))
        else:
            summarize(data)
    except (OSError, ValueError, TypeError, KeyError, IndexError, ArithmeticError, StopIteration) as exc:
        print("FAIL", exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
