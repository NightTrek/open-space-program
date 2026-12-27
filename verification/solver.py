"""Local Z3 adapter for the explicitly listed, trusted verification models."""
import argparse
import ctypes
from ctypes.util import find_library
from pathlib import Path
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parent
Z3_BANNER = re.compile(r"Z3 (?:version )?[0-9]+(?:\.[0-9]+)+(?: - [0-9]+ bit| C API)?")
PROPELLANT = "propellant/ledger.smt2"
REVIEW = "review/intake.smt2"
THEOREMS = ("debit", "first-cutoff", "bracket", "shared-oxidizer", "separation")
MODELS = {
    "claims/claims.smt2": (
        ("P1 no false positives", "unsat"),
        ("P2 one of the endpoints witnesses every overlap", "unsat"),
        ("C1 dropping the leaf filter admits false positives", "sat"),
        ("P3 one serial step preserves exclusion", "unsat"),
        ("P4 no different label can lose its claim", "unsat"),
        ("C2 grant of a disjoint second record is possible", "sat"),
        ("C3 omitting one incumbent check breaks exclusion", "sat"),
    ),
    "claims/generations.smt2": (
        ("G1 original release cannot delete a distinct guarded reissue or cross modes", "unsat"),
        ("G2 two unguarded acquisitions admit the old release", "sat"),
        ("G3 generation reuse would defeat the check", "sat"),
        ("G4 a legitimate guarded release exists even with a distinct successor", "sat"),
    ),
    "staging/ownership.smt2": (
        ("staging-root", "sat", "unsat"),
        ("staging-step", "sat", "unsat"),
        ("staging-transfer", "sat", "unsat"),
        ("stale-link-witness", "sat"),
    ),
    "coast/invariants.smt2": (
        ("coast-flow", "sat", "unsat"),
        ("coast-area", "sat", "unsat"),
        ("coast-ellipse", "sat", "unsat"),
        ("velocity-sign-witness", "sat"),
        ("leapfrog-energy-witness", "sat"),
    ),
    PROPELLANT: tuple((name, "sat", "unsat") for name in THEOREMS) + (("overwrite-witness", "sat"),),
    REVIEW: (
        ("accounting-step", "sat", "unsat"),
        ("exact-bundle", "sat", "unsat"),
        ("invalidation", "sat", "unsat"),
        ("superseded", "sat", "unsat"),
        ("ignore-attempt-witness", "sat"),
        ("reuse-attempt-witness", "sat"),
    ),
}


class SolverError(ValueError):
    """Local diagnostics that can be printed without revealing solver output."""


def check(output, expected):
    answers = [line.strip() for line in output.splitlines() if line.strip()]
    if answers != [item for row in expected for item in row]:
        raise SolverError("Unexpected Z3 response. Check every obligation and its controls.")
    return {row[0]: list(row[1:]) for row in expected}


def model_bytes(model):
    source = model.read_bytes()
    if b"\0" in source:
        raise SolverError("Embedded NUL would truncate the solver input.")
    return source


def library(name, model):
    # The Z3 C API is also available on installations without a CLI or z3py.
    source = model_bytes(model)
    z3 = ctypes.CDLL(name)
    ptr, text = ctypes.c_void_p, ctypes.c_char_p
    for func, result, args in (
        (z3.Z3_get_full_version, text, []), (z3.Z3_mk_config, ptr, []),
        (z3.Z3_del_config, None, [ptr]), (z3.Z3_mk_context, ptr, [ptr]),
        (z3.Z3_set_error_handler, None, [ptr, ptr]), (z3.Z3_get_error_code, ctypes.c_int, [ptr]),
        (z3.Z3_del_context, None, [ptr]), (z3.Z3_eval_smtlib2_string, text, [ptr, text])
    ):
        func.restype, func.argtypes = result, args
    version = "Z3 " + z3.Z3_get_full_version().decode() + " C API"
    config = z3.Z3_mk_config()
    context = z3.Z3_mk_context(config)
    z3.Z3_del_config(config)
    try:
        # The default C error handler can terminate Python with exit 1. That
        # exit is reserved for a specific counterexample in the review model.
        z3.Z3_set_error_handler(context, None)
        output = z3.Z3_eval_smtlib2_string(context, source)
        if z3.Z3_get_error_code(context) or not output:
            raise SolverError("Z3 could not evaluate the model. Check its declarations and queries.")
        return version, output.decode()
    finally:
        z3.Z3_del_context(context)


def solve(args, model):
    tool = None if args.library else (args.z3 or shutil.which("z3"))
    if tool:
        model_bytes(model)  # Apply the same input check to the file-based CLI.
        version = subprocess.check_output([tool, "-version"], text=True, stderr=subprocess.STDOUT).strip()
        output = subprocess.check_output([tool, "-smt2", str(model)], text=True, stderr=subprocess.STDOUT)
    else:
        name = args.library or find_library("z3")
        if not name:
            raise SolverError("Provide --z3 EXECUTABLE or --library LIBZ3 for this optional check.")
        version, output = library(name, model)
    if not Z3_BANNER.fullmatch(version):
        raise SolverError("Unrecognized Z3 version. Check your local installation.")
    return version, output


def main(models=None):
    import json
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--z3", action="append", metavar="EXECUTABLE")
    modes.add_argument("--library", action="append", metavar="LIBZ3")
    parser.add_argument("--json", action="store_true", help="Print all checked solver answers as JSON")
    args = parser.parse_args()
    for key in ("z3", "library"):
        choices = getattr(args, key)
        if choices is not None:
            if len(choices) != 1 or not choices[0].strip():
                parser.error(f"Specify one nonempty --{key} path, or omit it for automatic discovery.")
            setattr(args, key, choices[0])
    evidence = {}
    try:
        for name in models or MODELS:
            version, output = solve(args, ROOT / name)
            evidence[name] = {"solver": version, "answers": check(output, MODELS[name])}
    except SolverError as error:
        parser.exit(1, f"FAIL {name} {error}\n")
    except (AttributeError, OSError, subprocess.SubprocessError, ValueError) as error:
        parser.exit(1, f"FAIL {name} {type(error).__name__}. Check --z3 EXECUTABLE or --library LIBZ3.\n")
    if args.json:
        print(json.dumps(evidence, indent=2))
    else:
        for name, result in evidence.items():
            print(name, result["solver"])
            for key, answers in result["answers"].items():
                print("PASS", key, *answers)


if __name__ == "__main__":
    main()
