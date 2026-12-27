"""Finite controller claims at one solved instant per flight fixture."""
from collections import deque
from dataclasses import dataclass, replace


@dataclass(frozen=True)
class State:
    # Each claim identifies a flight's primary. A shared pilot claims both.
    claims: frozenset[tuple[int, str]]
    selected: int = 1
    piece: int = 0

    def labels(self, flight):
        return sorted(owner for target, owner in self.claims if target == flight)

    def owner(self):
        if self.piece:
            return "detached"
        return "+".join(self.labels(self.selected)) or "manual"


START = {
    "powered": State(frozenset({(1, "ascent")})),
    "burn": State(frozenset({(1, "burn")})),
    "runway": State(frozenset({(1, "aircraft")})),
    "separated": State(frozenset({(1, "ascent")})),
    "docking": State(frozenset({(1, "locked"), (2, "locked")})),
}
COMMON = ("pitch=2", "pitch=-0.5", "restore", "roundtrip")
EXTRA = {
    "powered": ("hold", "throttle", "cut", "arm-empty"),
    "separated": ("primary", "booster"),
    "docking": ("lead", "receiver", "release"),
}


def requests(case, state):
    yield from COMMON
    yield from EXTRA.get(case, ())
    if state.piece:
        yield "guide"


def step(case, state, action, mutant=False):
    if action == "restore":
        return True, START[case]
    if action == "roundtrip":
        return True, state
    if action in ("primary", "booster"):
        return True, replace(state, piece=int(action == "booster"))
    if action in ("lead", "receiver"):
        return True, replace(state, selected=1 if action == "lead" else 2)
    if action == "release":
        if state.owner() != "locked":
            return False, state
        return True, replace(state, claims=frozenset({(1, "berthing"), (2, "berthing")}))
    if action in ("guide", "arm-empty") or state.owner() == "locked":
        return False, state
    if action == "pitch=2" and not mutant:
        return False, state
    if state.piece or (state.owner() == "attitude" and action in ("throttle", "cut")):
        return action != "pitch=2", state
    # Relinquish the selected primary or the complete shared session.
    kept = frozenset((i, kind) for i, kind in state.claims
                     if i != state.selected and kind != "berthing")
    if action == "hold":
        kept |= {(state.selected, "attitude")}
    return action != "pitch=2", replace(state, claims=kept)


def check(case, state, action, mutant=False):
    accepted, after = step(case, state, action, mutant)
    if not accepted and after != state:
        raise ValueError(f"rejection changed owner {state.owner()} to {after.owner()}")
    if any(len(after.labels(i)) > 1 for i in (1, 2)):
        raise ValueError(f"overlapping claims {after.claims}")
    for kind in ("berthing", "locked"):
        if (kind in after.labels(1)) != (kind in after.labels(2)):
            raise ValueError(f"orphaned {kind} claim")
    if action in ("primary", "booster", "lead", "receiver", "roundtrip") or (
            state.piece and action != "restore"):
        if state.claims != after.claims:
            raise ValueError("focus or local request changed primary claims")
    if accepted and action == "pitch=-0.5" and not state.piece and after.owner() != "manual":
        raise ValueError("manual pitch left an active pilot")
    return accepted, after


def explore(mutant=False):
    """Breadth first. Expand each (fixture, state) once, including self-loops."""
    pending = deque((case, start, ()) for case, start in START.items())
    seen = set(START.items())
    edges = rejected = depth = 0
    while pending:
        case, state, prefix = pending.popleft()
        for action in requests(case, state):
            path = prefix + (action,)
            try:
                accepted, after = check(case, state, action, mutant)
            except ValueError as error:
                raise ValueError(f"{case} / {' / '.join(path)}: {error}") from error
            edges += 1
            rejected += not accepted
            depth = max(depth, len(path))
            if (case, after) not in seen:
                seen.add((case, after))
                pending.append((case, after, path))
    return f"{len(seen)} states, {edges} transitions, {rejected} rejected, depth {depth}"
