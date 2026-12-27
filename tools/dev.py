"""Choose a contributor workflow from the repository root."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
GUIDE = """Open Orbit contributor checks

  python3 tools/dev.py exercise --agents N  Rehearse guarded claims and handoffs offline
  python3 tools/dev.py packet TASK     Plan work and a handoff from the task graph
  python3 tools/dev.py quick           Run offline Python checks, or --list
  python3 tools/dev.py review          Map local changes to owners, risks and commands
  python3 tools/dev.py focus SUITE     Reproduce one journey, add --rendered for images
  python3 tools/dev.py proof           Replay selected models, add --prove for Z3
  python3 tools/dev.py self-test       Check production alone in a fresh player profile
  python3 tools/dev.py full            Run both game modes and production on a clean commit
  python3 tools/dev.py evidence PATH   Inspect a full reports folder or ZIP without running it

Start with quick. Use --help after a command to see options. Review and packet are
plans. Run code only from a trusted checkout. See CONTRIBUTING.md for examples."""


def main(args=None):
    args = list(sys.argv[1:] if args is None else args)
    if not args or args[0] in ("-h", "--help"):
        print(GUIDE)
        return 0
    verb = args.pop(0)
    if verb == "quick":
        from devtools.quick import main as action
    elif verb == "exercise":
        from devtools.exercise import main as action
    elif verb == "packet":
        from devtools.packet import main as action
    elif verb == "self-test":
        from devtools.production import main as action
    elif verb == "full":
        from devtools.full import main as action
    elif verb == "review":
        from review import main as action
    elif verb == "evidence":
        from review_evidence import main as action
    elif verb in ("proof", "focus"):
        if verb == "proof":
            script = "verification/run.py"
        else:
            script = "tools/check.py"
            if not args or args[0].startswith("-"):
                print("Usage: python3 tools/dev.py focus SUITE [--rendered] [check.py options]")
                print("List suite names with python3 tools/check.py --list-suites")
                return 0 if args in (["--help"], ["-h"]) else 2
            # check.py accepts option abbreviations. Do not silently run a different journey.
            if any(arg.split("=", 1)[0] in ("--s", "--su", "--sui", "--suit", "--suite")
                   for arg in args[1:]):
                print("Supply the suite once, immediately after focus.", file=sys.stderr)
                return 2
            args.insert(0, "--suite")
        return subprocess.run([sys.executable, "-B", ROOT / script, *args], cwd=ROOT).returncode
    else:
        print("Unknown command. Run python3 tools/dev.py for help.", file=sys.stderr)
        return 2
    return action(args)


if __name__ == "__main__":
    sys.dont_write_bytecode = True
    sys.exit(main())
