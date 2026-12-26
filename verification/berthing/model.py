"""Finite endpoint and controller model. Independent of Godot and its checkpoint format."""
from collections import deque
from itertools import product
from typing import NamedTuple


class End(NamedTuple):
    port: int = 0
    partner: int = 0
    partner_port: int = 0
    owner: str = "manual"


FREE = (End(),) * 3


class State(NamedTuple):
    live: tuple = FREE
    saved: tuple | None = None


class Command(NamedTuple):
    action: str
    flight: int = 0
    port: int = 0


COMMANDS = (
    *(Command("pair", tug, port) for tug in (1, 3) for port in (6, 2, 1)),
    Command("contact"),
    *(Command(action, flight) for action in ("release", "end", "manual") for flight in (1, 2, 3)),
    Command("save"), Command("restore"), Command("damaged"),
)


def step(state, command, *, mutant=False):
    """One serialized range request or a successful contact event from the solver."""
    action, flight, port = command
    slots = list(state.live)
    if action == "save":
        return State(state.live, state.live), True
    if action == "restore":
        if state.saved is None:
            return state, False
        return State(state.saved, state.saved), True
    if action == "damaged":
        return state, False
    if action == "pair":
        if port not in (2, 6) or slots[flight - 1].partner or slots[1].partner:
            return state, False
        slots[flight - 1] = End(2, 2, port, "berthing")
        slots[1] = End(port, flight, 2, "berthing")
    else:
        # A contact belongs to the current approach. Launch 2 is always its receiver.
        i = 1 if action == "contact" else flight - 1
        end = slots[i]
        j = end.partner - 1
        if action in ("end", "manual"):
            if end.owner == "locked" or not end.partner:
                return state, action == "manual" and not end.partner
            slots[i] = slots[j] = End()
        elif action in ("contact", "release"):
            capture = action == "contact"
            if end.owner != ("berthing" if capture else "locked"):
                return state, False
            owner = "locked" if capture else "berthing"
            slots[i] = end._replace(owner=owner)
            if capture or not mutant:
                slots[j] = slots[j]._replace(owner=owner)
        else:
            raise ValueError("unknown model command")
    return State(tuple(slots), state.saved), True


class Counterexample(Exception):
    def __init__(self, reason, trace):
        super().__init__(reason)
        self.trace = trace


def check(slots, trace):
    occupied = set()
    for flight, end in enumerate(slots, 1):
        if end == End():
            continue
        if end.partner in occupied:
            raise Counterexample("multiple partners for one flight", trace)
        occupied.add(end.partner)
        if end.partner == flight or end.partner not in (1, 2, 3):
            raise Counterexample("invalid partner", trace)
        if slots[end.partner - 1] != End(end.partner_port, flight, end.port, end.owner):
            raise Counterexample("nonreciprocal endpoints", trace)


def explore(*, mutant=False):
    """Breadth-first search to a fixed point. Each edge has unit cost."""
    initial = State()
    seen = {initial}
    queue = deque([(initial, ())])
    transitions = rejected = 0
    while queue:
        before, prefix = queue.popleft()
        for command in COMMANDS:
            if command.action == "contact" and before.live[1].owner != "berthing":
                continue  # Contact is an observation, available only during an approach.
            trace = prefix + (command,)
            after, accepted = step(before, command, mutant=mutant)
            transitions += 1
            if not accepted:
                rejected += 1
                if before != after:
                    raise Counterexample("lossy rejection", trace)
            check(after.live, trace)
            if after.saved is not None:
                check(after.saved, trace)
            if after.saved != (before.live if command.action == "save" else before.saved):
                raise Counterexample("checkpoint changed unexpectedly", trace)
            if command.action == "restore" and accepted and after.live != before.saved:
                raise Counterexample("restored a different pair", trace)
            if after not in seen:
                seen.add(after)
                queue.append((after, trace))

    # Independently enumerate the allowed shapes, including an unused save slot.
    shapes = {FREE}
    for owner, port in product(("berthing", "locked"), (2, 6)):
        tug = End(2, 2, port, owner)
        shapes.add((tug, End(port, 1, 2, owner), End()))
        shapes.add((End(), End(port, 3, 2, owner), tug))
    if seen != {State(live, saved) for live in shapes for saved in shapes | {None}}:
        raise AssertionError("reachable states differ from the legal live and saved configurations")
    return {"states": len(seen), "transitions": transitions, "rejected": rejected}
