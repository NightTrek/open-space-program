"""Finite intake scheduler and exact-bundle specification, independent of production code."""
from collections import deque
from typing import NamedTuple

RUNS = ("original", "retry", "changed", "restored")
MODES = ("headless", "rendered", "production-self-test")


class Observation(NamedTuple):
    source: int
    mode: str
    passed: bool


class Verdict(NamedTuple):
    complete: bool
    missing: tuple[str, ...]
    failed: tuple[str, ...]
    duplicates: tuple[str, ...]
    stale: int
    malformed: int


def oracle(run, bundle):
    """Success requires exactly the three specified records in any permutation."""
    wanted = {Observation(run, mode, True) for mode in MODES}
    complete = len(bundle) == len(wanted) and set(bundle) == wanted
    current = [record for record in bundle if record and record.source == run]
    modes = [record.mode for record in current]
    failures = {record.mode for record in current if not record.passed}
    malformed = bundle.count(None)
    return Verdict(complete, tuple(m for m in MODES if m not in modes),
                   tuple(m for m in MODES if m in failures),
                   tuple(m for m in MODES if modes.count(m) > 1),
                   len(bundle) - len(current) - malformed, malformed)


def edges(run, bundle):
    if run + 1 < len(RUNS):
        switch = f"replace {RUNS[run]} with {RUNS[run + 1]} and "
        yield run + 1, bundle, switch + "keep bundle"
        yield run + 1, (), switch + "clear bundle"

    # A worker may publish again after any number of replacements.
    for source in range(run, -1, -1):
        for mode in MODES:
            for passed in (True, False):
                row = Observation(source, mode, passed)
                action = f"{RUNS[source]} {mode} {'pass' if passed else 'fail'}"
                yield run, (*bundle, row), action
    yield run, (*bundle, None), "malformed"


def projection(run, verdict):
    # Once stale, always stale. Every subsequent run has a distinct identity.
    return (run, verdict.missing, verdict.failed, verdict.duplicates,
            bool(verdict.stale), bool(verdict.malformed))


def explore(compare):
    """Check all outgoing events of a shortest representative per abstract state."""
    start = oracle(0, ())
    compare(0, (), start, ())
    queue = deque([(0, (), start, ())])
    seen = {projection(0, start)}
    transitions = replacements = complete_states = invalidations = late_failures = 0
    while queue:
        run, bundle, before, trace = queue.popleft()
        complete_states += before.complete
        for dest, updated, event in edges(run, bundle):
            after = oracle(dest, updated)
            path = (*trace, event)
            compare(dest, updated, after, path)
            transitions += 1
            replacements += dest != run
            invalidations += before.complete and not after.complete
            late_failures += before.complete and bool(after.failed)
            key = projection(dest, after)
            if key not in seen:
                seen.add(key)
                queue.append((dest, updated, after, path))

    # Each mode can be absent, one pass, one failure, repeated passes or a
    # repetition containing a failure. Only later runs admit stale records.
    size = 5 ** len(MODES) * 2 * (1 + 2 * (len(RUNS) - 1))
    if len(seen) != size or complete_states != len(RUNS):
        raise ValueError("Incomplete coverage of the intake model")
    return dict(states=len(seen), transitions=transitions, replacements=replacements,
                complete_states=complete_states, invalidations=invalidations, late_failures=late_failures)
