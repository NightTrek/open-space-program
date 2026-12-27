"""Replay the same sensors and stock launches in isolated copies of two trusted cores."""
import argparse
import json
import os
from pathlib import Path
import shutil
from statistics import median
import subprocess
import sys
import tempfile

try:
    import resource
except ImportError:
    resource = None

HERE = Path(__file__).resolve().parent
CURRENT = HERE.parents[1]


def run(root, script, prefix):
    engine = shutil.which(os.environ.get("GODOT", "godot"))
    if not engine:
        raise ValueError("Set GODOT to a trusted editor executable")
    with tempfile.TemporaryDirectory() as folder:
        project = Path(folder)
        shutil.copytree(root / "core", project / "core")
        (project / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        if script == "observe.gd":
            (project / "tests/rigid").mkdir(parents=True)
            for name in ("rigid.gd", "rigid/passive_drag.gd"):
                shutil.copyfile(CURRENT / "tests" / name, project / "tests" / name)
        shutil.copyfile(HERE / script, project / script)
        env = os.environ.copy()
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"):
            env[key] = str(project / key)
        command = [str(Path(engine).resolve()), "--headless", "--quit", "--script", script]
        if resource:
            start = resource.getrusage(resource.RUSAGE_CHILDREN).ru_utime
        result = subprocess.run(command, cwd=project, env=env, text=True, capture_output=True)
        cpu = resource.getrusage(resource.RUSAGE_CHILDREN).ru_utime - start if resource else None
        text = result.stdout + "\n" + result.stderr
        if result.returncode or "ERROR:" in text:
            raise ValueError(text[-1600:])
        return [json.loads(s[len(prefix):]) for s in text.splitlines() if s.startswith(prefix)], cpu


def work(root):
    traces, _ = run(root, "observe.gd", "PASSIVE ")
    expected = [(case, 120 * 2**i) for i in range(9) for case in ("single", "pair", "wind")]
    if [(t["case"], t["hz"]) for t in traces] != expected:
        raise ValueError("Incomplete refinement sweep")
    for t in traces:
        previous = t["start"]
        single = t["case"] == "single"
        if len(t["samples"]) != (1 if single else 4):
            raise ValueError("Incomplete work trace")
        for i, current in enumerate(t["samples"], 1):
            if current["age_s"] != i / 120 or previous["power_w"] >= 0 or current["contact_count"]:
                raise ValueError(f"Unexpected time, active load or contact in {t['case']} at {t['hz']} Hz")
            if not 0 <= current["energy_j"] < previous["energy_j"]:
                raise ValueError(f"{t['case']} {t['hz']} Hz tick {i}, energy "
                                 f"{previous['energy_j']:.9g} → {current['energy_j']:.9g} J")
            if single and current["relative_mps"][0] <= 0:
                raise ValueError(f"Reversal at {t['hz']} Hz, {current['relative_mps'][0]:.9g} m/s")
            previous = current
        if single:
            print(f"{t['hz']:5} Hz, single {previous['relative_mps'][0]:.6f} m/s", end="")
        elif t["case"] == "pair":
            print(f", pair at 4/120 s {previous['energy_j']:.3f} J")
    print("27 trajectories checked in the gas frame", flush=True)


def compare(reference):
    history = {}
    times = {}
    # Equal launches in both orders. Verify every sample, including repeats.
    for name, root in (("base", reference), ("new", CURRENT), ("new", CURRENT), ("base", reference)):
        records, cpu = run(root, "nominal.gd", "NOMINAL ")
        if [(r["trial"], r["model"]) for r in records] != [
                (trial, model) for trial in range(3) for model in ("spire", "swift")]:
            raise ValueError(f"Missing launch on {name}")
        for r in records:
            key = r["model"]
            if r["tick"] != 1200 or len(r["snapshots"]) != 10:
                raise ValueError(f"Truncated {key} launch on {name}")
            expected = history.setdefault(key, r["snapshots"])
            for second, (a, b) in enumerate(zip(expected, r["snapshots"]), 1):
                if a != b:
                    raise ValueError(f"{name} {key} trial {r['trial']} first mismatch at {second} s")
            times.setdefault((key, name), []).append(r["microseconds"] / 1e6)
        if cpu is not None:
            print(f"{name} Godot user CPU including startup and snapshots, {cpu:.3f} s", flush=True)
    for model in history:
        for name in ("base", "new"):
            samples = times[model, name]
            print(f"{model} {name}, 10 s of flight, median wall {median(samples):.3f} s, "
                  f"range {min(samples):.3f}–{max(samples):.3f} s")
    print("120 matched checkpoints per build, including repeats")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--against", type=Path, help="Also time stock flights against this trusted checkout")
    mode.add_argument("--control", type=Path, help="Apply the work check to the original failing checkout")
    args = parser.parse_args()
    try:
        work(args.control or CURRENT)
        if args.against:
            compare(args.against)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        print(exc, file=sys.stderr)
        return 1
    print("PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
