"""Replay finite histories against an isolated copy of the real editor."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from model import DEPTH, History, journeys, paths

HERE = Path(__file__).resolve().parent


def snapshot(design):
    """Two axial parts with lengths 2.5 m and 4 m. No rotations or rounding."""
    parts = []
    for identifier in (design.root, design.child):
        if not identifier:
            continue
        child = identifier == design.child
        trimmed = child and design.trimmed
        height = (2.5 + 4) / 2 * (1 if design.above else -1) if child else 0
        parts.append({
            "id": identifier, "part_id": "swift_fuselage" if child else "swift_cockpit",
            "parent": design.root if child else 0, "link": 0,
            "port": ("top" if design.above else "bottom") if child else "",
            "mate": ("bottom" if design.above else "top") if child else "",
            "stage": 2 if trimmed else 0, "fill": 0.25 if trimmed else 1, "enabled": not trimmed,
            "pose": [0, height, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1],
        })
    return {"schema": "open-orbit/craft-1", "name": "New vehicle", "bay": design.bay,
            "serial": design.serial, "selected": design.selected, "parts": parts}


def expected(state, accepted):
    frames = [snapshot(frame) for frame in state.frames]
    return {"accepted": accepted, "current": frames[state.cursor],
            "can_undo": state.cursor > 0, "can_redo": state.can_redo,
            "backward": frames[:state.cursor][::-1], "forward": frames[1:]}


def compare(name, expected, actual):
    if isinstance(expected, dict) and isinstance(actual, dict):
        if expected.keys() != actual.keys():
            raise ValueError(f"{name} differing keys {sorted(expected.keys() ^ actual.keys())}")
        for key in expected:
            compare(f"{name}.{key}", expected[key], actual[key])
    elif isinstance(expected, list) and isinstance(actual, list):
        compare(f"{name}.length", len(expected), len(actual))
        for i, (left, right) in enumerate(zip(expected, actual)):
            compare(f"{name}[{i}]", left, right)
    elif expected != actual or isinstance(expected, bool) != isinstance(actual, bool):
        raise ValueError(f"{name} expected {expected!r}, observed {actual!r}")


def break_history(project):
    # Only mutate the temporary copy. A bad attachment now destroys the future.
    source = project / "core/drafting/plan.gd"
    text = source.read_text(encoding="utf-8")
    marker = "if not work.reason.is_empty():\n\t\treturn _reject(work.reason)"
    if text.count(marker) != 1:
        raise ValueError("Expected one rejection in Plan.apply")
    change = marker.replace("return", "_redo.clear()\n\t\treturn")
    source.write_text(text.replace(marker, change), encoding="utf-8")


def replay(cases, engine, mutant):
    editor = shutil.which(engine)
    if not editor:
        raise ValueError("Set GODOT to a trusted editor executable")
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        shutil.copytree(HERE.parents[1] / "core", root / "core")
        if mutant:
            break_history(root)
        (root / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        shutil.copyfile(HERE / "observe.gd", root / "observe.gd")
        traces = [path for path, _, _ in cases]
        (root / "paths.json").write_text(json.dumps(traces), encoding="utf-8")
        env = os.environ.copy()
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"):
            env[key] = str(root / key)
        run = subprocess.run([str(Path(editor).resolve()), "--headless", "--quit", "-s", "observe.gd"],
                             cwd=root, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        output = root / "observations.jsonl"
        if run.returncode or "ERROR:" in run.stdout or not output.is_file():
            raise ValueError("Godot observation failed\n" + run.stdout)
        with output.open(encoding="utf-8") as rows:
            for (path, state, accepted), row in zip(cases, rows, strict=True):
                compare(" ".join(path), expected(state, accepted), json.loads(row))
        print(run.stdout.splitlines()[0])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mutant", action="store_true", help="Break redo on rejection in a copy. Expect exit 1.")
    args = parser.parse_args()
    edges = list(paths())
    extra = list(journeys())
    try:
        replay(edges + extra, os.environ.get("GODOT", "godot"), args.mutant)
    except (ValueError, OSError) as exc:
        print(exc, file=sys.stderr)
        return 1
    if args.mutant:
        print("Mutant survived the history checks", file=sys.stderr)
        return 2
    reach = {History()} | {state for _, state, _ in edges}
    print(f"PASS depth {DEPTH}, {len(reach)} histories, {len(edges)} edges "
          f"({sum(not ok for _, _, ok in edges)} rejected), {len(extra)} additional journey steps")
    return 0


if __name__ == "__main__":
    sys.exit(main())
