"""Reader CLI. Matching a trusted receipt is different from checking content alone."""
import sys
from dataclasses import asdict
import json
from pathlib import Path

from suites import Registry, decode_json
from .bundle import inspect_bundle
from devtools.options import Once, Parser, UsageError
from .state import Intake, valid_intake

ROOT = Path(__file__).resolve().parents[2]


def run(argv=None, *, registry=None):
    parser = Parser(prog="python3 tools/dev.py evidence", allow_abbrev=False,
        description="Inspect full reports or a flat Flight checks ZIP offline. No extraction or approval.")
    parser.add_argument("reports", type=Path, help="directory containing checks.json, or its ZIP")
    parser.add_argument("--archive-digest", action=Once, help="independent GitHub artifact digest, sha256:… for a ZIP")
    parser.add_argument("--receipt", action=Once, type=Path, help="receipt from a trusted runner, separate from the candidate")
    for field in ("base", "head", "tree", "attempt"):
        parser.add_argument("--" + field, action=Once, help="independently expected " + field)
    parser.add_argument("--json", action="store_true")
    argv = list(sys.argv[1:] if argv is None else argv)
    try:
        args = parser.parse_args(argv)
    except UsageError as exc:
        if "--json" in argv:
            print(json.dumps({"status": "invalid", "error": str(exc), "archive_digest_checked": False}))
        else:
            print(exc, file=sys.stderr)
        return 2
    expected = Intake(args.base, args.head, args.tree, args.attempt)
    specified = [args.receipt, *asdict(expected).values()]
    bound = all(specified)
    result = {"status": "invalid", "archive_digest_checked": False,
              "trust": "verify runner, exit codes and freshness independently"}
    problem = "Check the local registry, report directory and receipt format"
    try:
        if not bound and any(item is not None for item in specified):
            problem = "Matching needs --receipt, --base, --head, --tree and --attempt together"
            raise ValueError(problem)
        if bound and not valid_intake(expected):
            problem = "Use complete, nonzero Git object IDs and a fresh attempt ID"
            raise ValueError(problem)
        if registry is None:
            registry = Registry.read(ROOT / "tests")
        try:
            bundle = inspect_bundle(args.reports, registry, archive_digest=args.archive_digest)
        except ValueError as exc:
            problem = str(exc)
            raise
        result.update(asdict(bundle), archive_digest_checked=args.archive_digest is not None)
        if bound:
            problem = "Check the separate trusted receipt and its format"
            if args.receipt.is_symlink() or not args.receipt.is_file():
                raise ValueError(problem)
            data = decode_json(args.receipt.read_text(encoding="utf-8"))
            decision = bundle.compare(expected, data)
            result["decision"] = asdict(decision)
            result["status"] = "matched" if decision.complete else "mismatch"
        else:
            result["status"] = "content-only"
    except (OSError, ValueError):
        result["error"] = problem

    if args.json:
        print(json.dumps(result, sort_keys=True))
    elif "error" in result:
        print(result["error"])
    else:
        print(f'{result["phases"]} phases per mode, {result["headless"]} headless checks, '
              f'{result["rendered"]} rendered checks, {result["images"]} screenshots and a self-test log.')
        if result["archive_digest_checked"]:
            print("ZIP matches the separately supplied SHA-256 digest.")
        if not bound:
            print("Content only. Source, exit codes, revision and retry identity are unverified.")
        elif decision.complete:
            print("Content matches the supplied receipt and intake. Verify runner trust separately.")
        else:
            print("Receipt mismatch", json.dumps(result["decision"], sort_keys=True))
        print("No approval or merge decision.")
    return 0 if result["status"] in ("content-only", "matched") else 1
