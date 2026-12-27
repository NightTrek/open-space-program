"""Verify the documented observations and fault witnesses of standalone experiments."""
import json
import math
import re

GODOT_BANNER = re.compile(r"Godot Engine v[0-9]+(?:\.[0-9]+)+(?:\.[A-Za-z0-9_-]+)*"
                          r"(?: - https://godotengine\.org)?")
COMMANDS = {
    "berthing": (("berthing/check.py",), ("berthing/check.py", "--mutant")),
    "editor_history": (("editor_history/check.py",), ("editor_history/check.py", "--mutant")),
    "review": (("review/check.py", "--json"), ("review/check.py", "--json", "--mutant")),
    "thermal_balance": (("thermal_balance/check.py",), ("thermal_balance/check.py", "--mutant")),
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


def samples(line, template, field):
    """Keep only finite numbers in the documented positions of a text report."""
    pattern = r"(-?[0-9]+(?:\.[0-9]+)?(?:e[+-]?[0-9]+)?)".join(map(re.escape, template.split("{}")))
    match = re.fullmatch(pattern, line)
    require(match, field)
    values = list(map(float, match.groups()))
    require(all(map(math.isfinite, values)), field)
    return values


def thermal_balance(clean, fault):
    lines = clean.stdout.splitlines()
    require(len(lines) == 8 and GODOT_BANNER.fullmatch(lines[0]) and lines[-1] == "PASS",
            "thermal_balance.coverage")
    require(lines[1] == "4941 wall pairs checked at 120 Hz. Staging and resume at tick 73 + 3/8.",
            "thermal_balance.checkpoint")
    # The two-wall solution decays by exp(-pi/450) per tick. The report
    # rounds its signed transfers and temperatures to nine decimal places.
    directions = {}
    decay = math.exp(-2400 * math.pi / 450)
    joules = 32 * math.ulp(600000.0)
    kelvin = 16 * math.ulp(900.0)
    for i, (name, mean, sign) in enumerate((("hot", 450, -1), ("reversed", 750, 1)), 2):
        template = (f"{name} equilibrium {mean} K, part 1 transfer " +
                    "{} J at tick 1, tick 2400 temperatures {} K, {} K")
        transfer, first, second = samples(lines[i], template, name)
        heat = -sign * 90000 * math.expm1(-math.pi / 450)
        require(abs(transfer - heat) <= joules + 0.5e-9
                and max(abs(first - (mean - sign * 450 * decay)),
                        abs(second - (mean + sign * 150 * decay))) <= 2400 * kelvin + 0.5e-9,
                name)
        directions[name] = dict(first_transfer_j=transfer, final_k=[first, second])
    balance, temperature, transfer = samples(lines[4], "Maximum errors in the controlled cases were "
        "{} J balance, {} K temperature, {} J transfer", "thermal_balance.errors")
    flow, = samples(lines[5], "13 crossflow wall pairs checked at 120 Hz. Maximum balance error {} J",
                    "thermal_balance.crossflow")
    # Bound printed peaks by the largest existing per-tick allowance in
    # each group, rounded to the same five significant figures as check.py.
    for value, ticks, scale in ((balance, 2400, joules), (transfer, 2400, joules),
                                (temperature, 2400, kelvin), (flow, 12, joules)):
        require(0 <= value <= float(f"{ticks * scale:.5g}"), "thermal_balance.errors")
    speed, tick = samples(lines[6], "Crossflow peak speed {} m/s at tick {}", "thermal_balance.peak")
    # Tick zero starts at 1,000 m/s. A later peak is an observation.
    require(tick in range(13) and speed >= 1000 and (tick != 0 or speed == 1000), "thermal_balance.peak")
    witness = "hot tick 1 part 1 energy balance 626.949982233 J exceeds 3.725e-09 J"
    require(fault.stdout.splitlines() == [lines[0]] and fault.stderr.splitlines() == [witness],
            "thermal_balance.control")
    return dict(godot=lines[0], hz=120, wall_pairs=4941, directions=directions,
                max_error=dict(balance_j=balance, temperature_k=temperature, transfer_j=transfer),
                crossflow=dict(wall_pairs=13, peak_mps=speed, tick=int(tick), max_balance_j=flow),
                control=witness)


def replay(name, execute):
    normal, mutant = COMMANDS[name]
    clean = execute(*normal)
    clean.check_returncode()
    require(not clean.stderr, f"{name}.stderr")
    fault = execute(*mutant)
    require(fault.returncode == 1, f"{name}.control.exit_code")
    adapters = {"berthing": berthing, "editor_history": editor_history,
                "review": review, "thermal_balance": thermal_balance}
    return adapters[name](clean, fault)
