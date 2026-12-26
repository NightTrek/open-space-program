"""Local Z3 adapter for the explicitly listed, trusted verification models."""
import argparse
import ctypes
from ctypes.util import find_library
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
PROPELLANT = "propellant/ledger.smt2"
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
}


def check(output, expected):
    answers = [line.strip() for line in output.splitlines() if line.strip()]
    if answers != [item for row in expected for item in row]:
        raise ValueError("Unexpected Z3 response. Check every obligation and its controls.\n" + output)
    return {row[0]: list(row[1:]) for row in expected}


def library(name, model):
    # The Z3 C API is also available on installations without a CLI or z3py.
    z3 = ctypes.CDLL(name)
    ptr, text = ctypes.c_void_p, ctypes.c_char_p
    for func, result, args in (
        (z3.Z3_get_full_version, text, []), (z3.Z3_mk_config, ptr, []),
        (z3.Z3_del_config, None, [ptr]), (z3.Z3_mk_context, ptr, [ptr]),
        (z3.Z3_del_context, None, [ptr]), (z3.Z3_eval_smtlib2_string, text, [ptr, text])
    ):
        func.restype, func.argtypes = result, args
    version = "Z3 " + z3.Z3_get_full_version().decode() + " C API"
    config = z3.Z3_mk_config()
    context = z3.Z3_mk_context(config)
    z3.Z3_del_config(config)
    try:
        return version, z3.Z3_eval_smtlib2_string(context, model.read_bytes()).decode()
    finally:
        z3.Z3_del_context(context)


def solve(args, model):
    tool = args.z3 or shutil.which("z3")
    if tool and not args.library:
        version = subprocess.check_output([tool, "-version"], text=True).strip()
        output = subprocess.check_output([tool, "-smt2", str(model)], text=True, stderr=subprocess.STDOUT)
        return version, output
    name = args.library or find_library("z3")
    if not name:
        raise ValueError("Provide --z3 EXECUTABLE or --library LIBZ3 for this optional check.")
    return library(name, model)


def main(models=None):
    import json
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--z3")
    modes.add_argument("--library")
    parser.add_argument("--json", action="store_true", help="Print all checked solver answers as JSON")
    args = parser.parse_args()
    evidence = {}
    try:
        for name in models or MODELS:
            version, output = solve(args, ROOT / name)
            evidence[name] = {"solver": version, "answers": check(output, MODELS[name])}
    except (AttributeError, OSError, subprocess.SubprocessError, ValueError) as error:
        parser.exit(1, f"FAIL {error}\n")
    if args.json:
        print(json.dumps(evidence, indent=2))
    else:
        for name, result in evidence.items():
            print(name, result["solver"])
            for key, answers in result["answers"].items():
                print("PASS", key, *answers)


if __name__ == "__main__":
    main()
