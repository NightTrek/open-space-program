"""Verify the documented observations and fault witnesses of standalone experiments."""
import json
import re

GODOT_BANNER = re.compile(r"Godot Engine v[0-9]+(?:\.[0-9]+)+(?:\.[A-Za-z0-9_-]+)*"
                          r"(?: - https://godotengine\.org)?")
COMMANDS = {
    "berthing": (("berthing/check.py",), ("berthing/check.py", "--mutant")),
    "editor_history": (("editor_history/check.py",), ("editor_history/check.py", "--mutant")),
    "review": (("review/check.py", "--json"), ("review/check.py", "--json", "--mutant")),
}


def unique(pairs):
    row = dict(pairs)
    if len(row) != len(pairs):
        raise ValueError("Repeated evidence field")
    return row


class InvalidEvidence(ValueError):
    """A field name supplied by this runner, safe to show in the summary."""


def require(condition, field):
    if not condition:
        raise InvalidEvidence(field)


def exact(actual, expected, field):
    """Keep JSON booleans distinct from counts and IDs, even in nested arrays."""
    require(type(actual) is type(expected), field)
    if isinstance(expected, dict):
        require(actual.keys() == expected.keys(), field)
        for key, value in expected.items():
            exact(actual[key], value, f"{field}.{key}")
    elif isinstance(expected, list):
        require(len(actual) == len(expected), field)
        for index, value in enumerate(expected):
            exact(actual[index], value, f"{field}[{index}]")
    else:
        require(actual == expected, field)


def document(process):
    require(not process.stderr, "stderr")
    row = json.loads(process.stdout, object_pairs_hook=unique)
    require(isinstance(row, dict), "report")
    return row


def berthing(clean, fault):
    report = document(clean)
    production = report.get("production")
    require(isinstance(production, dict), "production")
    engine = production.get("godot")
    require(isinstance(engine, str) and GODOT_BANNER.fullmatch(engine), "godot")
    first = production.get("first_rejection")
    # The transient reason is free text. Only publish the observed command and slots.
    require(isinstance(first, dict) and isinstance(first.pop("reason", None), str), "first_rejection.reason")
    exact(report, {
        "model": dict(states=90, transitions=1660, rejected=1059),
        "production": dict(godot=engine, trials=4, commands=108, live_states=9,
                           unchanged_rejections=40, exact_restores=16, first_rejection={
                               "step": 3, "command": ["pair", 1, 6],
                               "endpoints": [[2, 2, 6, "locked"], [6, 1, 2, "locked"], [0, 0, 0, "manual"]],
                           }),
    }, "berthing")
    control = document(fault)
    exact(control, {"failure": "nonreciprocal endpoints",
                    "trace": [["pair", 1, 6], ["contact", 0, 0], ["release", 1, 0]]}, "berthing.control")
    return dict(report, control=control)


def editor_history(clean, fault):
    lines = clean.stdout.splitlines()
    require(len(lines) == 2 and GODOT_BANNER.fullmatch(lines[0]), "editor_history.godot")
    counts = dict(depth=5, histories=648, edges=1511, rejected=478, additional_journey_steps=76)
    summary = ("PASS depth {depth}, {histories} histories, {edges} edges ({rejected} rejected), "
               "{additional_journey_steps} additional journey steps")
    require(lines[1] == summary.format(**counts), "editor_history.coverage")
    # A missing engine also exits 1. Only the shortest lost-redo witness counts.
    witness = "root child undo bad_socket.can_redo expected True, observed False"
    require(not fault.stdout and fault.stderr.splitlines() == [witness], "editor_history.control")
    return dict(counts, godot=lines[0], control=witness)


def review(clean, fault):
    report = document(clean)
    expected = {
        "solver_requested": False,
        "exploration": dict(states=1750, transitions=32750, replacements=2500,
                            complete_states=4, invalidations=70, late_failures=12),
        "attempt_control": {
            "trace": ["replace original with retry and keep bundle", "retry headless pass",
                      "retry rendered pass", "original production-self-test pass"],
            "expected": dict(complete=False, missing=["production-self-test"], failed=[],
                             duplicates=[], stale=1, malformed=0),
            "observed": dict(complete=True, missing=[], failed=[], duplicates=[], stale=0, malformed=0),
        },
    }
    exact(report, dict(expected, status="passed"), "review")
    exact(document(fault), dict(expected, status="failed"), "review.control")
    # The enclosing run reports its own status and any separate solver selection.
    return {key: report[key] for key in ("exploration", "attempt_control")}


def replay(name, execute):
    normal, mutant = COMMANDS[name]
    clean = execute(*normal)
    clean.check_returncode()
    require(not clean.stderr, f"{name}.stderr")
    fault = execute(*mutant)
    require(fault.returncode == 1, f"{name}.control.exit_code")
    adapters = {"berthing": berthing, "editor_history": editor_history, "review": review}
    return adapters[name](clean, fault)
