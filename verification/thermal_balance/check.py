"""Compare production heat telemetry with an independent two-wall energy budget."""
import argparse
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from balance import HZ, equilibrium, measure

HERE = Path(__file__).resolve().parent
END = 2400
CUT = 73
HOT = (900, 300)


def observe(mutant, crossflow):
    godot = shutil.which(os.environ.get("GODOT", "godot"))
    if not godot:
        raise ValueError("Set GODOT to a trusted editor executable")
    with tempfile.TemporaryDirectory() as work:
        project = Path(work)
        shutil.copytree(HERE.parents[1] / "core", project / "core")
        if mutant:
            path = project / "core/rigid/thermal.gd"
            text = path.read_text(encoding="utf-8")
            update = "b.temperature_k += transfer / cb"
            if text.count(update) != 1:
                raise ValueError("Expected one parent temperature update")
            path.write_text(text.replace(update, "# Missing heat at the parent"), encoding="utf-8")
        (project / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        shutil.copyfile(HERE / "observe.gd", project / "observe.gd")
        env = os.environ.copy()
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"):
            env[key] = str(project / key)
        args = [str(Path(godot).resolve()), "--headless", "--quit", "-s", "observe.gd"]
        if crossflow:
            args.extend(["--", "--crossflow"])
        run = subprocess.run(args, cwd=project, env=env, text=True,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        output = project / "observations.jsonl"
        if run.returncode or "ERROR:" in run.stdout or not output.is_file():
            raise ValueError("Godot observation failed\n" + run.stdout)
        print(run.stdout.splitlines()[0])
        with output.open(encoding="utf-8") as rows:
            return [json.loads(row) for row in rows]


def check_channels(walls):
    if not (walls[1]["absorbed_j"] > 0 and all(w["radiated_j"] > 0 for w in walls)
            and walls[0]["phase_j"] == 1000 and walls[1]["phase_j"] == 0):
        raise ValueError("Mixed case did not exercise incoming heat, radiation and phase storage")


def compare(rows):
    cases = {"hot": (HOT, range(END + 1)), "reversed": (HOT[::-1], range(END + 1)),
             "equal": ((450, 450), range(121)), "mixed": (HOT, range(13)),
             "resumed": (HOT, (CUT, END)), "staged": (HOT, (CUT, CUT + 1, END))}
    pending = {(name, t) for name, (_, ticks) in cases.items() for t in ticks}
    peaks = (0.0, 0.0, 0.0)
    samples = {}
    for row in rows:
        name, tick = row["case"], row["tick"]
        key = name, tick
        if type(tick) is not int or key not in pending:
            raise ValueError(f"Unexpected or duplicate reading {key}")
        pending.remove(key)
        phase = 0.375 if tick == CUT and name in ("hot", "staged", "resumed") else 0
        if row["hz"] != HZ or row["phase"] != phase:
            raise ValueError(f"{key} wrong clock")
        if name == "mixed" and (row["speed_mps"] != 1000 or row["angular_rps"] != [0, 0, 0]):
            raise ValueError(f"{key} mixed fixture changed speed or started spinning")
        elapsed = CUT if name == "staged" else tick
        try:
            errors = measure(cases[name][0], elapsed, row["walls"], mixed=name == "mixed")
        except ValueError as exc:
            raise ValueError(f"{name} tick {tick} {exc}") from exc
        peaks = tuple(map(max, peaks, errors))
        samples[key] = row["walls"]
    if pending:
        raise ValueError(f"Missing observation {min(pending)}")
    for tick in cases["resumed"][1]:
        if samples["resumed", tick] != samples["hot", tick]:
            raise ValueError(f"Restore changed wall records at tick {tick}")
    for tick in cases["staged"][1]:
        if samples["staged", tick] != samples["hot", CUT]:
            raise ValueError(f"Heat changed after separation at tick {tick}")
    check_channels(samples["mixed", 12])
    print(f"{len(samples)} wall pairs checked at {HZ} Hz. Staging and resume at tick {CUT} + 3/8.")
    for name in ("hot", "reversed"):
        start = cases[name][0]
        final = samples[name, END]
        print(f"{name} equilibrium {equilibrium(start):g} K, part 1 transfer "
              f"{samples[name, 1][0]['conducted_j']:.9f} J at tick 1, "
              f"tick {END} temperatures {final[0]['temperature_k']:.9f} K, {final[1]['temperature_k']:.9f} K")
    print("Maximum errors in the controlled cases were %.5g J balance, %.5g K temperature, %.5g J transfer" % peaks)


def check_crossflow(rows):
    """Apply the original energy thresholds to all broadside ticks."""
    if [row["tick"] for row in rows] != list(range(13)):
        raise ValueError("Missing or repeated crossflow tick")
    failures = []
    max_balance = 0.0
    for row in rows:
        tick = row["tick"]
        if type(tick) is not int or row["hz"] != HZ or row["phase"] != 0:
            raise ValueError(f"Crossflow tick {tick} wrong clock")
        speed = row["speed_mps"]
        if type(speed) not in (int, float) or not math.isfinite(speed) or speed < 0 or (tick == 0 and speed != 1000):
            raise ValueError(f"Crossflow tick {tick} invalid speed")
        try:
            balance, _, _ = measure(HOT, tick, row["walls"], mixed=True)
            max_balance = max(max_balance, balance)
        except ValueError as exc:
            spacing = math.ulp(row["walls"][0]["radiated_j"])
            failures.append(f"crossflow tick {tick} {exc}. Part 1 radiation spacing {spacing:.5g} J")
    check_channels(rows[-1]["walls"])
    peak = max(rows, key=lambda row: row["speed_mps"])
    if not failures:
        print(f"{len(rows)} crossflow wall pairs checked at {HZ} Hz. Maximum balance error {max_balance:.5g} J")
    print(f"Crossflow peak speed {peak['speed_mps']:.6g} m/s at tick {peak['tick']}", flush=True)
    if failures:
        raise ValueError(f"{failures[0]}. {len(failures)} ticks failed.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--mutant", action="store_true", help="Omit the parent update in a copy. Expect exit 1.")
    modes.add_argument("--crossflow", action="store_true", help="Run just the broadside comparison.")
    args = parser.parse_args()
    try:
        rows = observe(args.mutant, args.crossflow)
        if not args.crossflow:
            compare([row for row in rows if row["case"] != "crossflow"])
        if args.mutant:
            print("Missing heat escaped detection", file=sys.stderr)
            return 2
        check_crossflow([row for row in rows if row["case"] == "crossflow"])
    except (ValueError, KeyError, OSError) as exc:
        print(exc, file=sys.stderr)
        if args.mutant and not str(exc).startswith("hot tick 1 part 1 energy balance "):
            return 2
        return 1
    print("PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
