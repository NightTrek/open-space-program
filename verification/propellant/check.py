"""Cross-check a disposable production copy. No solver or external packages required."""
import argparse
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import oracle

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]


def observe(inputs, godot, mutant):
    engine = shutil.which(godot)
    if not engine:
        raise ValueError("Supply the Godot editor via GODOT or --godot.")
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        for script in (PROJECT / "core").rglob("*.gd"):
            dest = root / script.relative_to(PROJECT)
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(script, dest)
        if mutant:
            source = root / "core/propellants/feed.gd"
            contents = source.read_text(encoding="utf-8")
            old = "out.used += spent"
            if contents.count(old) != 1:
                raise ValueError("Expected one separate-feed meter update in Feed.draw.")
            source.write_text(contents.replace(old, "out.used = spent"), encoding="utf-8")
        (root / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        shutil.copyfile(HERE / "observe.gd", root / "observe.gd")
        (root / "inputs.json").write_text(json.dumps(inputs, allow_nan=False), encoding="utf-8")
        env = os.environ.copy()
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"):
            env[key] = str(root / key)
        run = subprocess.run([str(Path(engine).resolve()), "--headless", "--quit", "-s", "observe.gd"],
                             cwd=root, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        output = root / "observations.json"
        if run.returncode or "ERROR:" in run.stdout or not output.is_file():
            raise ValueError("Godot observation failed\n" + run.stdout)
        return run.stdout.splitlines()[0], json.loads(output.read_text(encoding="utf-8"))


class Comparison:
    def __init__(self):
        self.worst = {}

    def same(self, name, actual, expected):
        if type(actual) is not type(expected) or actual != expected:
            raise ValueError(f"{name}: expected {expected!r}, observed {actual!r}")

    def close(self, name, actual, expected, units, scale):
        if type(actual) not in (int, float) or not math.isfinite(actual) or actual < 0:
            raise ValueError(f"{name}: invalid measurement {actual!r}")
        error = abs(actual - float(expected))
        tolerance = 64 * math.ulp(float(scale))
        if error > tolerance:
            raise ValueError(f"{name}: expected {float(expected):.17g} {units}, observed "
                             f"{actual:.17g} {units}, error {error:.12g} {units} > {tolerance:.3g} {units}")
        self.worst[units] = max(error, self.worst.get(units, 0))

    def interval(self, case, row):
        name, _, stock, _, _, _ = case
        expected = oracle.expected(case)
        self.same(name + ".name", row["name"], name)
        for key, unit in (("used_kg", "kg"), ("seconds", "s"), ("flow_kg_s", "kg/s")):
            self.close(name + "." + key, row[key], expected[key], unit, expected[key])
        for key in ("starved", "depleted"):
            self.same(name + "." + key, row[key], expected[key])
        self.same(name + ".tank_count", len(row["tanks"]), len(stock))
        for i, (actual, left) in enumerate(zip(row["tanks"], expected["tanks"])):
            self.close(f"{name}.tank[{i}]", actual, left, "kg", stock[i])
            if actual > stock[i]:
                raise ValueError(f"{name}.tank[{i}]: stock increased")
        self.close(name + ".inventory", math.fsum([row["used_kg"], *row["tanks"]]),
                   sum(stock), "kg", sum(stock))

    def flight(self, trial, observation):
        name = f"flight/{trial['hz']}/{trial['collar']}/{trial['ethanol']}/{trial['oxygen']}"
        if trial.get("both"):
            name += "/both"
        states, events = oracle.cold_start(trial)
        self.same(name + ".events", len(observation["events"]), len(events))
        for observed, reference in zip(observation["events"], events):
            self.close(name + ".cutoff", observed, reference, "s", 0.5)
        parts = ["pod", "ethanol_160", "cinderleaf_160", trial["collar"],
                 "oxygen_160", "propane_160", "highwind_160"]
        collar = 30 if trial["collar"] == "split_160" else 47.4
        dry = [700, 87, 255, collar, 117, 93, 304]
        initial = states["start"]
        total = sum(dry) + float(sum(initial))
        for phase, fuel in states.items():
            ledgers = observation[phase]
            label = name + "." + phase
            groups = (range(3), range(3, 7)) if phase in ("cut", "finish") else (range(7),)
            self.same(label + ".bodies", len(ledgers), len(groups))
            for ids, ledger in zip(groups, ledgers):
                tag = label + f".part{ids.start + 1}"
                ticks = {"start": 0, "finish": trial["hz"]}.get(phase, trial["hz"] // 2)
                self.same(tag + ".tick", ledger["tick"], ticks)
                self.same(tag + ".pending", ledger["partial_tick"], 0.0)
                records = ledger["parts"]
                self.same(tag + ".part_count", len(records), len(ids))
                for i, record in zip(ids, records):
                    part = f"{label}.part{i + 1}"
                    if not isinstance(record, list) or len(record) != 3:
                        raise ValueError(f"{part}.record: expected [id, hardware, residual_kg]")
                    # List equality would accept True or 1.0 in place of the integer ID 1.
                    self.same(part + ".id", record[0], i + 1)
                    self.same(part + ".hardware", record[1], parts[i])
                    self.close(f"{label}.tank{i + 1}", record[2], fuel[i], "kg", initial[i])
                stock = sum(fuel[i] for i in ids)
                burned = sum(initial[i] - fuel[i] for i in ids)
                mass = sum(dry[i] for i in ids) + float(stock)
                self.close(tag + ".fuel", ledger["fuel_kg"], stock, "kg", total)
                self.close(tag + ".burned", ledger["burned_kg"], burned, "kg", total)
                self.close(tag + ".mass", ledger["mass_kg"], mass, "kg", total)
            observed = math.fsum(l["mass_kg"] + l["burned_kg"] for l in ledgers)
            self.close(label + ".combined", observed, total, "kg", total)
        # After the per-part checks, require exact residual carry-over at separation.
        cut = [part for ledger in observation["cut"] for part in ledger["parts"]]
        self.same(name + ".partition", cut, observation["before"][0]["parts"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    parser.add_argument("--mutant", action="store_true", help="Run the broken meter witness. Expected exit 1.")
    parser.add_argument("--json", action="store_true", help="Return machine-readable measurements")
    args = parser.parse_args()
    cases = list(oracle.cases())
    if args.mutant:
        cases = cases[:1]
    flights = [] if args.mutant else list(oracle.flights())
    inputs = {"intervals": [oracle.request(c) for c in cases], "flights": flights}
    version, measured = observe(inputs, args.godot, args.mutant)
    if not args.json:
        print(version, flush=True)
    check = Comparison()
    check.same("interval count", len(measured["intervals"]), len(cases))
    for case, row in zip(cases, measured["intervals"]):
        check.interval(case, row)
    intervals = check.worst
    if not args.json:
        print(f"PASS {len(cases)} intervals. Peak absolute errors", intervals)
    check = Comparison()
    check.same("flight count", len(measured["flights"]), len(flights))
    for trial, row in zip(flights, measured["flights"]):
        check.flight(trial, row)
    if args.json:
        print(json.dumps(dict(godot=version, intervals=len(cases), flights=len(flights),
                              interval_max_error=intervals, flight_max_error=check.worst), allow_nan=False))
    else:
        print(f"PASS {len(flights)} staged flights. Peak absolute errors", check.worst)


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, TypeError, ValueError, ArithmeticError) as error:
        print("FAIL", error, file=sys.stderr)
        sys.exit(1)
