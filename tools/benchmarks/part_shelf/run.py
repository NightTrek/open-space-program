"""Replay the part shelf in disposable profiles, or compare two completed runs."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[3]
BAYS = ("vertical", "horizontal")


def replay(bay, rendered, changed):
    command = [os.environ.get("GODOT", "godot")]
    command += ["--audio-driver", "Dummy"] if rendered else ["--headless"]
    command += ["--path", str(ROOT), "-s", "tools/benchmarks/part_shelf/browse.gd", "--", bay]
    if changed:
        command.append("--changed")
    print(f"Starting {bay} in a fresh profile", file=sys.stderr, flush=True)
    with tempfile.TemporaryDirectory(prefix="part-shelf-") as home:
        env = dict(os.environ, HOME=home, XDG_DATA_HOME=home, XDG_CONFIG_HOME=home,
                   XDG_CACHE_HOME=home, APPDATA=home, LOCALAPPDATA=home, USERPROFILE=home)
        run = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if run.returncode or "ERROR:" in run.stdout or f"DONE {bay} flask ok" not in run.stdout:
        sys.exit(run.stdout)
    if changed:
        sys.exit("Changed selection passed unexpectedly.")
    records = [json.loads(row[6:]) for row in run.stdout.splitlines() if row.startswith("TRACE ")]
    report, = [json.loads(row[7:]) for row in run.stdout.splitlines() if row.startswith("REPORT ")]
    if report["rendered"] != rendered or [r[0] for r in records] != [t["action"] for t in report["times"]]:
        sys.exit("Incomplete replay or unexpected renderer.")
    print(f"Finished {bay}, {len(records)} steps", file=sys.stderr, flush=True)
    return {"trace": records, **report}


def fields(record, strings=(), counts=(), lists=()):
    return (isinstance(record, dict)
            and all(isinstance(record.get(k), str) for k in strings)
            and all(type(record.get(k)) is int and record[k] >= 0 for k in counts)
            and all(isinstance(record.get(k), list) and all(isinstance(v, str) for v in record[k])
                    for k in lists))


def validate(run, bay, rendered):
    label = ("rendered " if rendered else "headless ") + bay
    if not fields(run, ("engine", "os", "cpu", "display", "adapter")) or not run["engine"]:
        sys.exit(f"Invalid {label} metadata.")
    if run.get("rendered") is not rendered:
        sys.exit("Expected headless then rendered reports from the same engine.")
    size = run.get("window")
    if not isinstance(size, list) or len(size) != 2 or not all(type(n) is int and n > 0 for n in size):
        sys.exit(f"Invalid {label} window.")
    # Anchor both arrays to the route, even if both files lost or reordered the same step.
    search = ("focus", "t", "ta", "tan", "tank", "down", "up", "preview")
    actions = ["workshop"] + (["aircraft"] if bay == "horizontal" else []) + ["anchor"]
    actions += ["cold." + s for s in search] + ["clear", "Engines", "Tanks", "other", "reset"]
    actions += ["warm." + s for s in search]
    for key in ("trace", "times"):
        if not isinstance(run.get(key), list) or len(run[key]) != len(actions):
            sys.exit(f"Invalid {label} {key} length. Expected {len(actions)} steps.")
    for action, row, sample in zip(actions, run["trace"], run["times"]):
        if not isinstance(row, list) or len(row) != 3 or row[0] != action:
            sys.exit(f"Invalid {label} trace. Expected {action}.")
        if not fields(row[1], ("query", "category", "picked", "inspector"), ("total", "start"),
                      ("ids", "chosen", "preview")):
            sys.exit(f"Invalid {label} state at {action}.")
        if not fields(row[2], counts=("resources", "nodes", "meshes", "restyled")):
            sys.exit(f"Invalid {label} counts at {action}.")
        if not isinstance(sample, dict) or sample.get("action") != action:
            sys.exit(f"Invalid {label} timing order. Expected {action}.")
        required = ["dispatch_us", "frame_us", "frames", "row_draws"]
        if rendered:
            required += ["post_draw_us", "draw_calls"]
        if action == "clear" or action.startswith(("cold.t", "warm.t")) or "filter_us" in sample:
            required.append("filter_us")
        if not fields(sample, counts=required):
            sys.exit(f"Invalid {label} timing fields at {action}.")


def check_flask(bay, action, state):
    # browse.gd clicks Part0 on both visits. Agreement alone can hide a wrong pick.
    for field in ("picked", "inspector", "chosen", "preview", "ids"):
        expected = "flask" if field in ("picked", "inspector") else ["flask"]
        actual = state[field][:1] if field == "ids" else state[field]
        if actual != expected:
            sys.exit(f"Invalid {bay} at {action}. {field} expected {expected}, got {actual}.")


def compare(paths):
    try:
        headless, drawn = (json.loads(path.read_text(encoding="utf-8")) for path in paths)
    except (OSError, ValueError, RecursionError) as error:
        sys.exit(f"Invalid comparison input. {error}")
    for report, rendered in ((headless, False), (drawn, True)):
        if not isinstance(report, dict) or set(report) != set(BAYS):
            sys.exit("Invalid report. Expected vertical and horizontal bays.")
        for bay in BAYS:
            validate(report[bay], bay, rendered)
    # Check every identity and mesh count in both bays before printing times.
    for bay in BAYS:
        a, b = headless[bay], drawn[bay]
        if a["engine"] != b["engine"] or a["engine"] != headless["vertical"]["engine"]:
            sys.exit("Expected headless then rendered reports from the same engine.")
        for left, right in zip(a["trace"], b["trace"], strict=True):
            if left[:2] != right[:2] or left[2]["meshes"] != right[2]["meshes"]:
                sys.exit(f"First mismatch in {bay} at {left[0]}\n{left}\n{right}")
            if left[0] in ("cold.preview", "warm.preview"):
                check_flask(bay, left[0], left[1])
    for bay in BAYS:
        a, b = headless[bay], drawn[bay]
        print(bay, "final", a["trace"][-1][1]["picked"], a["trace"][-1][2], b["trace"][-1][2])
    print("bay action dispatch_us(headless/drawn) next_frame_us(headless/drawn) post_draw_us calls")
    for bay in BAYS:
        for a, b in zip(headless[bay]["times"], drawn[bay]["times"], strict=True):
            print(bay, a["action"], f"{a['dispatch_us']}/{b['dispatch_us']}",
                  f"{a['frame_us']}/{b['frame_us']}", b["post_draw_us"], b["draw_calls"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--rendered", action="store_true", help="use a real display")
    mode.add_argument("--changed", action="store_true", help="click a different tank on return, expect failure")
    mode.add_argument("--compare", nargs=2, type=Path, metavar=("HEADLESS", "RENDERED"))
    args = parser.parse_args()
    if args.compare:
        compare(args.compare)
    else:
        print(json.dumps({bay: replay(bay, args.rendered, args.changed) for bay in BAYS}, indent=2))


if __name__ == "__main__":
    main()
