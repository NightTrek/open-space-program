"""Explore the ownership model and compare short traces with real workshop flights."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from model import Command, Counterexample, State, explore, step


def trial(tug, port):
    rival = 3 if tug == 1 else 1
    pair = Command("pair", tug, port)
    compete = Command("pair", rival, port)
    alternate = Command("pair", rival, 2 if port == 6 else 6)
    save, restore = Command("save"), Command("restore")
    return [
        pair, Command("contact"), pair, compete, alternate,
        Command("end", tug), Command("manual", 2),
        save, Command("damaged"), restore,
        Command("release", 2), Command("release", tug), compete,
        Command("end", tug), Command("pair", rival, 1), alternate,
        restore, Command("release", tug), Command("release", 2), Command("manual", 2),
        alternate, save, Command("end", 2), restore, Command("end", rival), save, restore,
    ]


def observe(godot, trials):
    root = Path(__file__).resolve().parents[2]
    with tempfile.TemporaryDirectory() as home:
        env = os.environ.copy()
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME",
                    "USERPROFILE", "APPDATA", "LOCALAPPDATA"):
            env[key] = home
        run = subprocess.run([godot, "--headless", "--quit", "-s", "verification/berthing/observe.gd",
                              "--", json.dumps(trials)], cwd=root, env=env, text=True,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if run.returncode or "ERROR:" in run.stdout:
        raise ValueError("Godot observation failed\n" + run.stdout)
    rows = [json.loads(line[4:]) for line in run.stdout.splitlines() if line.startswith("OBS ")]
    if len(rows) != len(trials):
        raise ValueError("missing or duplicate Godot trial")
    return run.stdout.splitlines()[0], rows


def compare(godot):
    trials = [trial(tug, port) for tug in (1, 3) for port in (6, 2)]
    engine, results = observe(godot, trials)
    checked = rejected = restores = 0
    first = None
    shapes = set()
    for commands, rows in zip(trials, results):
        state = State()
        if len(rows) != len(commands):
            raise ValueError("incomplete command trace")
        for index, (cmd, row) in enumerate(zip(commands, rows), 1):
            state, accepted = step(state, cmd)
            label = f"{commands[0]} step {index} {cmd}"
            if row["accepted"] is not accepted:
                raise ValueError(f"{label} expected accepted={accepted}, got {row['accepted']}")
            # Numeric equality alone also admits JSON true as ID 1 and false as 0.
            if (row["slots"] != [list(end) for end in state.live]
                    or any(isinstance(field, bool) for slot in row["slots"] for field in slot)):
                raise ValueError(f"{label} expected {state.live}, got {row['slots']}")
            if not accepted:
                if row["unchanged"] is not True:
                    raise ValueError(f"{label} changed the workshop after rejection")
                rejected += 1
                if first is None:
                    first = dict(step=index, command=cmd, endpoints=row["slots"], reason=row["reason"])
            if cmd.action == "restore":
                if row["exact"] is not True:
                    raise ValueError(f"{label} restored a different workshop")
                restores += 1
            checked += 1
            shapes.add(state.live)
    return dict(godot=engine, trials=len(trials), commands=checked, live_states=len(shapes),
                unchanged_rejections=rejected, exact_restores=restores, first_rejection=first)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--model-only", action="store_true", help="Explore the model without starting Godot")
    mode.add_argument("--mutant", action="store_true", help="Release only one endpoint. Expected exit 1.")
    args = parser.parse_args()
    result = {"model": explore(mutant=args.mutant)}
    if args.mutant:
        raise ValueError("asymmetric release escaped detection")
    if not args.model_only:
        result["production"] = compare(args.godot)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    try:
        main()
    except Counterexample as error:
        print(json.dumps({"failure": str(error), "trace": error.trace}, indent=2))
        sys.exit(1)
    except (OSError, KeyError, TypeError, ValueError) as error:
        print("FAIL", error, file=sys.stderr)
        sys.exit(2)
