"""Explore the controller model and check real, solved range handoffs."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

import model

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]

# Consecutive bad/good pitches also exercise a direct, rejection-free twin.
ROUTES = {
    "powered": "pitch=2 pitch=-0.5 restore arm-empty hold throttle cut throttle roundtrip pitch=2 pitch=-0.5",
    "burn": "pitch=2 pitch=-0.5 restore",
    "runway": "pitch=2 pitch=-0.5 restore",
    "separated": "booster guide roundtrip pitch=2 pitch=-0.5 roundtrip primary",
    "docking": "receiver pitch=-0.5 roundtrip release pitch=2 pitch=-0.5 lead pitch=2 pitch=-0.5 restore",
}


def plan(case):
    state = model.START[case]
    rows = []
    for action in ["start", *ROUTES[case].split()]:
        accepted = True
        if action != "start":
            if action not in model.requests(case, state):
                raise ValueError(f"{case} / {action} outside model")
            accepted, state = model.check(case, state, action)
        ids = (1, 2) if case == "docking" else (1,)
        rows.append(dict(action=action, accepted=accepted, owner=state.owner(),
                         selected=state.selected, piece=state.piece,
                         claims=[state.labels(i) for i in ids]))
    return rows


def replay(godot):
    engine = shutil.which(godot)
    if not engine:
        raise ValueError("Supply the Godot editor via GODOT or --godot.")
    cases = {case: plan(case) for case in model.START}
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        for script in (PROJECT / "core").rglob("*.gd"):
            dest = root / script.relative_to(PROJECT)
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(script, dest)
        (root / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        shutil.copyfile(HERE / "observe.gd", root / "observe.gd")
        (root / "cases.json").write_text(json.dumps(cases), encoding="utf-8")
        env = os.environ.copy()
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"):
            env[key] = str(root / key)
        run = subprocess.run([str(Path(engine).resolve()), "--headless", "--quit",
                              "-s", "observe.gd"], cwd=root, env=env, text=True,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        print(run.stdout, end="")
        expected = [f"PASS {case} {len(rows)}" for case, rows in cases.items()]
        actual = [line for line in run.stdout.splitlines() if line.startswith("PASS ")]
        if run.returncode or "ERROR:" in run.stdout or actual != expected:
            raise ValueError("Godot observation failed or incomplete")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mutant", action="store_true", help="release before checking pitch")
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    args = parser.parse_args()
    try:
        print("Model:", model.explore(args.mutant))
        if args.mutant:
            raise RuntimeError("The invalid pitch survived.")
        replay(args.godot)
    except ValueError as error:
        print("FAIL", error)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
