"""Run the trusted game's production self-test in a fresh player profile."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from devtools.options import Once, Parser, UsageError
from review_evidence.bundle import checkride

ROOT = Path(__file__).resolve().parents[2]
COMMAND = ("godot", "--headless", "--", "--self-test")


def launch(project, destination, profile):
    """Preserve even a failed attempt when given a new local log path."""
    command = [os.environ.get("GODOT", COMMAND[0]), *COMMAND[1:]]
    with tempfile.TemporaryDirectory() as home:
        with open(destination, "xb", opener=lambda path, flags: os.open(path, flags, 0o600)) as log:
            subprocess.run(command, cwd=project, check=True, stdout=log,
                           stderr=subprocess.STDOUT, env=profile(home))


def main(argv=None):
    parser = Parser(prog="python3 tools/dev.py self-test", description=__doc__, allow_abbrev=False)
    parser.add_argument("--log", action=Once, type=Path, help="keep a private log at a new path")
    try:
        args = parser.parse_args(argv)
    except UsageError as exc:
        print(exc, file=sys.stderr)
        return 2
    try:
        from check import profile
        with tempfile.TemporaryDirectory() as folder:
            log = args.log or Path(folder) / "checkride.log"
            launch(ROOT, log, profile)
            checkride(log.read_bytes())
    except FileExistsError:
        print("Choose a new --log path. No previous results were overwritten.", file=sys.stderr)
        return 1
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        print(f"Self-test failed ({type(exc).__name__}). Check GODOT, the project and the log path.",
              file=sys.stderr)
        print("Inspect the private log." if args.log else "Rerun with --log FILE for local details.", file=sys.stderr)
        return 1
    print("SELF-TEST PASS · production only. No full-run receipt created.")
    return 0
