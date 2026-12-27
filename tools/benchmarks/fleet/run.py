"""M57-02. Local headless fleet measurements, with no speed or memory budgets."""
import argparse
import json
import os
from pathlib import Path
import platform
import re
from statistics import median
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def validate_measurements(row):
    """Check a complete receipt before printing even the first sample."""
    where = f"{row['flights']} flights, sample {row['sample']}"
    digest = row.get("final_sha256")
    if not isinstance(digest, str) or not re.fullmatch("[0-9a-f]{64}", digest):
        raise SystemExit(f"Invalid final digest for {where}")

    def quantity(value, name, minimum=0):
        if type(value) is not int or value < minimum:
            raise SystemExit(f"Invalid {name} measurement for {where}")

    quantity(row.get("switches"), "switches", 1)
    quantity(row.get("checkpoint_bytes"), "checkpoint_bytes", 1)
    for key in ("setup", "snapshot", "save", "resume", "selection_batch"):
        quantity(row["us"].get(key), key)
    for key in ("first", "last", "resumed"):
        for value in row["us"][key]:
            quantity(value, key)
    for key in ("before_bytes", "single_roster_bytes"):
        memory = row.get(key)
        for counter in ("godot_static", "rss"):
            if not isinstance(memory, dict) or counter not in memory:
                raise SystemExit(f"Missing {counter} measurement for {where}")
            if memory[counter] is not None:
                quantity(memory[counter], counter)


def run(options):
    with tempfile.TemporaryDirectory(prefix="fleet-") as home:
        env = {k: os.environ[k] for k in ("PATH", "LD_LIBRARY_PATH", "LANG", "SYSTEMROOT", "WINDIR")
               if k in os.environ}
        env.update(dict.fromkeys(["HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME",
                                  "USERPROFILE", "APPDATA", "LOCALAPPDATA", "FLEET_PROFILE"], home))
        args = [os.getenv("GODOT", "godot"), "--headless", "--path", str(ROOT), "-s",
                "tools/benchmarks/fleet/sample.gd", "--", str(options.samples), str(options.ticks),
                *map(str, options.sizes)]
        result = subprocess.run(args, cwd=ROOT, env=env, text=True, encoding="utf-8",
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    lines = result.stdout.splitlines()
    if result.returncode or "ERROR:" in result.stdout:
        raise SystemExit("\n".join(s for s in lines if not s.startswith("SAMPLE "))
                         or f"Godot exited {result.returncode}")
    engine = [json.loads(s[7:]) for s in lines if s.startswith("ENGINE ")]
    rows = [json.loads(s[7:]) for s in lines if s.startswith("SAMPLE ")]
    expected = [(n, i + 1) for n in options.sizes for i in range(options.samples)]
    if len(engine) != 1 or lines[-1:] != [f"DONE {len(expected)}"] or [
            (r["flights"], r["sample"]) for r in rows] != expected:
        raise SystemExit("Incomplete fleet samples or engine report")
    hashes = {}
    for r in rows:
        n = r["flights"]
        if not isinstance(r.get("us"), dict):
            raise SystemExit(f"Missing time measurements for {n} flights")
        traces = [r["us"].get(k) for k in ("first", "last", "resumed")]
        if (r["tick"] != 2 * options.ticks or r["selected_ids"] != [1, n]
                or not all(isinstance(trace, list) for trace in traces)
                or list(map(len, traces)) != [r["tick"], r["tick"], options.ticks]):
            raise SystemExit(f"Incomplete tick trace for {n} flights")
        validate_measurements(r)
        if hashes.setdefault(n, r["final_sha256"]) != r["final_sha256"]:
            raise SystemExit(f"Final snapshot differs for {n} flights, sample {r['sample']}")
    return engine[0], rows


def summary(rows):
    print("Wall-time medians in us per operation. Memory is bytes. null means unsupported.")
    print("Flights  Setup  First/tick  Last/tick  Select  Snapshot  Save  Resume  Resumed/tick")
    for n in dict.fromkeys(r["flights"] for r in rows):
        group = [r for r in rows if r["flights"] == n]
        phases = ("setup", "snapshot", "save", "resume")
        med = {key: median(r["us"][key] for r in group) for key in phases}
        for key in ("first", "last", "resumed"):
            med[key] = median(value for r in group for value in r["us"][key])
        select = median(r["us"]["selection_batch"] / r["switches"] for r in group)
        print(n, med["setup"], med["first"], med["last"], round(select, 4),
              med["snapshot"], med["save"], med["resume"], med["resumed"], sep="  ")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sizes", type=int, nargs="*", default=[4, 8, 16], help="flight counts")
    parser.add_argument("--samples", type=int, default=3, help="rosters per size")
    parser.add_argument("--ticks", type=int, default=6, help="ticks before and again after saving")
    parser.add_argument("--hardware", default="unspecified", help="machine class, e.g. shared VM")
    options = parser.parse_args()
    # Each roster includes a full quartet. The two tick spans share one Godot Array.
    if any(n < 4 or n >= 2**31 for n in options.sizes):
        parser.error("each roster needs at least four flights and must fit a Godot Array")
    if not 0 < options.ticks < 2**30 or not 0 < options.samples < 2**63:
        parser.error("choose positive, representable tick and sample counts")
    build = dict(revision=git("rev-parse", "HEAD"), dirty=bool(git("status", "--porcelain")),
                 os=platform.system(), architecture=platform.machine(), **vars(options))
    engine, rows = run(options)
    if engine["physical_bytes"] <= 0:
        engine["physical_bytes"] = None
    print("BUILD", json.dumps({**build, **engine, "hz": 120, "mode": "headless"}))
    for row in rows:
        print("SAMPLE", json.dumps(row))
    print("MATCH  Exact selection, restore and continuation checks passed.")
    summary(rows)


if __name__ == "__main__":
    main()
