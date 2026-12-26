"""Explore staging and check real, fresh-process Godot cuts and restores offline."""
import argparse
from collections import Counter
from fractions import Fraction
import json
import math
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile

import model

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
PORT_ID = 2 ** 53 + 1
STARBOARD_ID = 2 ** 53
CAPACITY = {"ethanol_160": 1200, "oxygen_160": 1800}


def part(key, parent, hardware, *, port="bottom", stage=1, fill=1.0, enabled=True):
    # JSON input numbers would round adjacent IDs above 2**53 in Godot.
    return dict(id=str(key), parent=str(parent), model=hardware, port=port,
                stage=stage, fill=fill, enabled=enabled)


TRIALS = {
    "five": [
        part(1, 0, "pod"),
        part(2, 1, "split_160"),
        part(3, 2, "ethanol_160", fill=0.625),
        part(4, 3, "split_160"),
        part(5, 4, "oxygen_160", fill=0.375),
    ],
    "siblings": [
        part(77, 0, "pod"),
        part(PORT_ID, 77, "split_160", port="port"),
        part(19, PORT_ID, "ethanol_160", fill=0.375),
        part(30, 19, "flume_160"),
        part(40, 30, "oxygen_160", fill=0.5, enabled=False),
        part(STARBOARD_ID, 77, "split_160", port="starboard"),
        part(96, STARBOARD_ID, "ethanol_160", fill=0.0),
        part(88, 77, "flume_160", enabled=False),
        part(54, 88, "oxygen_160", fill=0.25),
    ],
    "powered": [
        part(1, 0, "pod"),
        part(2, 1, "ethanol_160", fill=0.75),
        part(3, 2, "flume_160"),
        part(4, 3, "oxygen_160", fill=0.5),
        part(5, 4, "flume_160", stage=2),
        part(6, 5, "cinderleaf_160", stage=0),
    ],
}

# Explicit fixture expectations. Body zero persists, new pieces append in
# release order. Compute memberships independently by undirected connectivity.
ROOTS = {"five": (1, 4, 2), "siblings": (77, 30, STARBOARD_ID, PORT_ID), "powered": (1, 3)}


def observe(trials, godot):
    engine = shutil.which(godot)
    if not engine:
        raise ValueError("Supply the Godot editor via GODOT or --godot.")
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        for script in (PROJECT / "core").rglob("*.gd"):
            dest = root / script.relative_to(PROJECT)
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(script, dest)
        (root / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        shutil.copyfile(HERE / "observe.gd", root / "observe.gd")
        (root / "trials.json").write_text(json.dumps(trials, allow_nan=False), encoding="utf-8")
        env = os.environ.copy()
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"):
            env[key] = str(root / key)
        results = {}
        for phase in ("launch", "resume"):
            run = subprocess.run([str(Path(engine).resolve()), "--headless", "--quit",
                                  "-s", "observe.gd", "--", phase], cwd=root, env=env,
                                 text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            output = root / f"{phase}.json"
            if run.returncode or "ERROR:" in run.stdout or not output.is_file():
                raise ValueError(f"Godot {phase} observation failed\n{run.stdout}")
            results[phase] = json.loads(output.read_text(encoding="utf-8"))
            if results[phase].keys() != trials.keys():
                raise ValueError(f"Missing or unexpected {phase} observations")
        version = next((line for line in run.stdout.splitlines() if line.startswith("Godot Engine v")), None)
        if not version:
            raise ValueError("Missing Godot version")
        return version.partition(" - ")[0], results


def same(field, observed, expected):
    if type(observed) is not type(expected) or observed != expected:
        raise ValueError(f"{field} expected {expected!r}, observed {observed!r}")


def kg(bits):
    value, = struct.unpack("<d", bytes.fromhex(bits))
    if not math.isfinite(value) or value < 0:
        raise ValueError("Invalid tank contents")
    return value


def exact_kg(field, bits, expected):
    if bits != struct.pack("<d", expected).hex():
        raise ValueError(f"{field} expected {expected!r} kg, observed {kg(bits)!r} kg")


def inventory(rows):
    # The binary64 observations are exact rationals. Add before rounding
    # once for display. A different component order cannot mask lost stock.
    return sum((Fraction(kg(row["stock"])) for row in rows), Fraction())


def verify(label, design, bodies, roots, stock, instant):
    parts = {int(row["id"]): row for row in design}
    parent = {key: int(row["parent"]) for key, row in parts.items()}
    cuts = set(roots[1:])
    expected = model.components(parent, cuts)
    rows = [row for body in bodies for row in body["parts"]]
    if any(type(row["id"]) is not int for row in rows):
        raise ValueError(f"{label} lost an integer part ID")
    counts = Counter(row["id"] for row in rows)
    for key in parts:
        same(f"{label}.part[{key}].copies", counts[key], 1)
    same(label + ".count", len(rows), len(parts))
    same(label + ".bodies", len(bodies), len(roots))
    for root, body in zip(roots, bodies):
        prefix = f"{label}.body[{root}]"
        ids = [row["id"] for row in body["parts"]]
        same(prefix + ".members", ids, sorted(expected[root]))
        same(prefix + ".tick", body["tick"], instant[0])
        same(prefix + ".phase", body["phase"], instant[1])
        for row in body["parts"]:
            key = row["id"]
            spec = parts[key]
            tag = f"{label}.part[{key}]"
            for field in ("model", "stage", "enabled", "fill"):
                same(tag + "." + field, row[field], spec[field])
            same(tag + ".parent", row["parent"], 0 if key in cuts else parent[key])
            same(tag + ".released", row["released"], key in cuts)
            exact_kg(tag + ".stock", row["stock"], stock[key])
        # Match the ordinary binary64 readout in stable ID order.
        fuel = 0.0
        for key in ids:
            fuel += stock[key]
        exact_kg(prefix + ".fuel", body["fuel"], fuel)
    same(label + ".inventory", inventory(rows), sum(map(Fraction, stock.values()), Fraction()))


def trace(name, launch, resume):
    design = TRIALS[name]
    roots = ROOTS[name]
    stock = {int(row["id"]): row["fill"] * CAPACITY.get(row["model"], 0) for row in design}
    instant = (0, 0.0)
    verify(name + ".start", design, launch["start"], roots[:1], stock, instant)
    if name == "powered":
        verify(name + ".ignition", design, launch["ignition"], roots[:1], stock, instant)
        instant = (63, 0.75)
        # Measure actual depletion with the collar feeding the motor. The
        # staging invariant starts here, independent of the burn model.
        residual = {row["id"]: kg(row["stock"]) for row in launch["before"][0]["parts"]}
        for key in (2, 4):
            if not 0 < residual[key] < stock[key]:
                raise ValueError(f"Expected partial depletion of tank {key}")
            stock[key] = residual[key]
    verify(name + ".before", design, launch["before"], roots[:1], stock, instant)
    verify(name + ".cut", design, launch["cut"], roots, stock, instant)
    same(name + ".focus", resume["focus"], 1)
    verify(name + ".restored", design, resume["restored"], roots, stock, instant)
    if name == "powered":
        # A second release on the restored, focused fragment.
        roots += (5,)
        verify(name + ".second", design, resume["second"], roots, stock, instant)
        verify(name + ".again", design, resume["again"], roots, stock, instant)
    # Keep adjacent large IDs distinct for JSON readers using binary64.
    groups = resume["again" if name == "powered" else "restored"]
    owners = [[str(p["id"]) for p in body["parts"]] for body in groups]
    return dict(owners=owners, tick=instant[0], partial_tick=instant[1],
                onboard_kg=float(sum(map(Fraction, stock.values()), Fraction())))


def controls(launch, mutant):
    evidence = {}
    design = TRIALS["five"]
    stock = {1: 0.0, 2: 0.0, 3: 750.0, 4: 0.0, 5: 675.0}
    for fault, key, copies in [("drop", 5, 0), ("copy", 4, 2)]:
        label = "five." + fault
        candidate = launch[fault]
        same(label + ".accepted", candidate["accepted"], False)
        same(label + ".unchanged", candidate["unchanged"], True)
        bodies = candidate["bodies"]
        total = inventory(p for body in bodies for p in body["parts"])
        same(label + ".inventory", total, Fraction(750 if fault == "drop" else 1425))
        try:
            verify(label, design, bodies, ROOTS["five"], stock, (0, 0.0))
        except ValueError as exc:
            if mutant == fault or str(exc) != f"{label}.part[{key}].copies expected 1, observed {copies}":
                raise
            evidence[fault] = dict(part=key, copies=copies, onboard_kg=float(total),
                                   rejected=True, unchanged=True)
        else:
            raise ValueError(f"Missed counterexample {fault}")
    return evidence


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    parser.add_argument("--through", default=6, type=int, help="Largest finite tree size to explore")
    parser.add_argument("--json", action="store_true", help="Print one machine-readable report on success")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--bounded-only", action="store_true", help="Run the independent Python search only")
    modes.add_argument("--mutant", choices=["drop", "copy"], help="Expose a damaged record. Expected exit 1.")
    args = parser.parse_args()
    report = {}
    if not args.mutant:
        report["bounded"] = model.explore(args.through)
    if not args.bounded_only:
        trials = {"five": TRIALS["five"]} if args.mutant else TRIALS
        report["godot"], data = observe(trials, args.godot)
        report["traces"] = {name: trace(name, data["launch"][name], data["resume"][name]) for name in trials}
        report["controls"] = controls(data["launch"]["five"], args.mutant)
    if args.json:
        print(json.dumps(report, allow_nan=False))
    else:
        for name, result in report.items():
            print("PASS", name, result)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, IndexError, AttributeError, struct.error) as error:
        print("FAIL", error, file=sys.stderr)
        sys.exit(1)
