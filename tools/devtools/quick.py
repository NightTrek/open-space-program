"""Run offline Python checks in a trusted checkout. No Godot or solver required."""
import json
import re
from pathlib import Path
import shlex
import subprocess
import sys

from devtools.fixtures import isolated_environment
from devtools.options import Parser, UsageError

ROOT = Path(__file__).resolve().parents[2]


def scripts(directory):
    for path in sorted(directory.iterdir()):
        if (path.is_symlink() or path.name.startswith(".") or path.name == "__pycache__"
                or not path.name.isprintable() or "\\" in path.name):
            continue
        if path.is_dir():
            yield from scripts(path)
        elif path.match("test_*.py") and path.is_file():
            yield (path.relative_to(ROOT).as_posix(),)


def discover():
    yield ("tools/tasks.py",)
    yield ("tools/contexts.py", "audit")
    for tree in ("tools", "verification"):
        directory = ROOT / tree
        if directory.is_dir() and not directory.is_symlink():
            yield from scripts(directory)


def check(args, listing):
    row = dict(command=shlex.join(["python3", "-B", *args]), status="listed", exit_code=None,
               tests=None, skipped=None)
    if listing:
        return row
    try:
        path = ROOT / args[0]
        if path.resolve(strict=True) != path or not path.is_file():
            raise OSError
        # The two test_check.py scripts need different local imports. Give every
        # script its own interpreter and keep all diagnostic text in direct reruns.
        process = subprocess.run([sys.executable, "-B", *args], cwd=ROOT, env=isolated_environment(),
                                 stdin=subprocess.DEVNULL,
                                 stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        # Standard unittest writes its summary to stderr. This is supplementary
        # information only. Other scripts and formats keep their exit-code result.
        summaries = re.findall(rb"^Ran ([0-9]+) tests? in [0-9.]+s\r?$", process.stderr, re.M)
        if summaries:
            row["tests"] = sum(map(int, summaries))
            skipped = re.findall(rb"^(?:OK|FAILED) \([^\r\n]*\bskipped=([0-9]+)", process.stderr, re.M)
            row["skipped"] = sum(map(int, skipped))
        row.update(status="passed" if process.returncode == 0 else "failed", exit_code=process.returncode)
    except (OSError, RuntimeError):
        row.update(status="unavailable")
    return row


def main(argv=None):
    parser = Parser(prog="python3 tools/dev.py quick", description=__doc__, allow_abbrev=False)
    parser.add_argument("--list", action="store_true", help="List commands without running them")
    parser.add_argument("--json", action="store_true", help="Print command status and exit codes")
    try:
        args = parser.parse_args(argv)
    except UsageError as error:
        print(error, file=sys.stderr)
        return 2
    try:
        commands = list(discover())
    except OSError:
        print("Cannot discover local Python checks. Inspect tools/ and verification/.", file=sys.stderr)
        return 1
    rows = [check(command, args.list) for command in commands]
    failed = [row for row in rows if row["status"] in ("failed", "unavailable")]
    if args.json:
        print(json.dumps(dict(mode="list" if args.list else "run", count=len(rows),
                              failed=None if args.list else len(failed), checks=rows), indent=2))
    elif args.list:
        print(f"{len(rows)} Python commands · No checks run")
        for row in rows:
            print(row["command"])
    else:
        print(f"{len(rows)} Python commands · {len(failed)} failed")
        tests = sum(row["tests"] or 0 for row in rows)
        skipped = sum(row["skipped"] or 0 for row in rows)
        print(f"unittest reported {tests} tests including {skipped} skipped")
        for command, row in zip(commands, rows, strict=True):
            if row["status"] != "passed":
                print(f"{row['status']} · rerun {row['command']}")
            elif Path(command[0]).name.startswith("test_") and (not row["tests"] or row["skipped"]):
                detail = ("no unittest count" if row["tests"] is None else
                          f"{row['tests']} tests, {row['skipped']} skipped")
                print(f"{detail} · inspect {row['command']}")
    return int(bool(failed))
