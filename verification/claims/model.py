"""Finite two-client claim protocol. No imports from the implementation."""
from collections import Counter, deque
from functools import lru_cache
from itertools import combinations
from typing import NamedTuple


class Call(NamedTuple):
    agent: str
    task: str
    paths: tuple = ()  # Empty denotes release. A valid claim always has a scope.

    def describe(self):
        action = "claim" if self.paths else "release"
        return " ".join((self.agent, action, self.task, *self.paths))


LABELS = ("blue", "red")
DEFINITIONS = (
    ("Hull", ("ship/",)),
    ("Port", ("./ship//port",)),
    ("Port", ("shipyard",)),  # Same task, different worktree's definition.
    ("Fin", ("ship/fin",)),
    ("Bundle", ("ship/port", "ship/port/rib", "shipyard/notes")),
)
COMMANDS = tuple(
    Call(agent, key, paths) for agent in LABELS
    for key, paths in DEFINITIONS + tuple((k, ()) for k in sorted(dict(DEFINITIONS)))
)


def components(raw):
    parts = tuple(s for s in raw.split("/") if s not in ("", "."))
    if not parts or raw.startswith("/") or ".." in parts or "\\" in raw:
        raise ValueError(f"invalid scope {raw}")
    return parts


def intersects(a, b):
    left, right = components(a), components(b)
    common = min(len(left), len(right))
    return left[:common] == right[:common]


@lru_cache(None)
def conflict(a, b):
    """Literal task equality or prefix comparison on normalized components."""
    return a.task == b.task or any(intersects(x, y) for x in a.paths for y in b.paths)


def serial(board, call):
    """Sequential specification. Return the resulting board and any rejection."""
    if call.paths:
        holders = sorted(f"{x.task} ({x.agent})" for x in board if conflict(x, call))
        if holders:
            return board, "Local claim conflict with " + ", ".join(holders)
        return board | {call}, ""
    holder = next((x for x in board if x.task == call.task), None)
    if holder is None:
        return board, f"No local claim for {call.task}"
    if holder.agent != call.agent:
        return board, f"Claim for {call.task} belongs to {holder.agent}"
    return board - {holder}, ""


def legal_boards(commands):
    """Independent enumeration. Every legal subset is constructible from empty."""
    claims = [c for c in commands if c.paths]
    for size in range(len(claims) + 1):
        for subset in combinations(claims, size):
            if not any(conflict(a, b) for a, b in combinations(subset, 2)):
                yield frozenset(subset)


def rows(call):
    """Expected index rows for a claim, including a key that is both leaf and branch."""
    for raw in call.paths:
        parts = components(raw)
        for n in range(1, len(parts) + 1):
            yield "/".join(parts[:n]), n == len(parts)


@lru_cache(None)
def indexed(held, request):
    return held.task == request.task or any(
        p == q and (leaf or final)
        for p, leaf in rows(held) for q, final in rows(request)
    )


def allowed(board, call):
    if call.paths:
        return not any(indexed(item, call) for item in board)
    return any(item.task == call.task and item.agent == call.agent for item in board)


class Counterexample(Exception):
    def __init__(self, reason, trace):
        super().__init__(reason)
        self.trace = trace


def transitions(state, commands, split):
    """Issue, BEGIN IMMEDIATE, refresh/check/stage, then commit or rollback."""
    board, clients = state
    for i, current in enumerate(clients):
        other = clients[1 - i]
        if current is None:
            for request in commands:
                # Worker slots are independent of labels. Labels can be reused.
                yield i, request, "issue", ("waiting", request), board
            continue
        phase, call = current
        if phase == "waiting":
            busy = other and (other[0] == "open" or (other[0] == "staged" and not split))
            if busy:
                yield i, call, "blocked", current, board
            else:
                yield i, call, "begin", ("open", call), board
        elif phase == "open":
            if allowed(board, call):
                yield i, call, "stage", ("staged", call), board
            else:
                yield i, call, "reject", None, board
        else:
            yield i, call, "rollback", None, board
            # The negative control drops the lock between check and write.
            # Even there, writers never hold two simultaneous SQLite write locks.
            if other and other[0] == "open":
                continue
            if call.paths:
                # The SQL primary key still protects exact IDs in the broken
                # protocol. It cannot catch collisions on overlapping paths.
                if any(c.task == call.task for c in board):
                    continue
                updated = board | {call}
            else:
                updated = frozenset(x for x in board if x.task != call.task)
            yield i, call, "commit", None, updated


def explore(commands=COMMANDS, *, split=False):
    """BFS to a fixed point. Reconstruct the shortest offending event history."""
    start = (frozenset(), (None, None))
    parents = {start: None}
    queue = deque([start])
    boards = set()
    counts = Counter()

    def fail(reason, source, event):
        trace = [event]
        while parents[source] is not None:
            source, previous = parents[source]
            trace.append(previous)
        raise Counterexample(reason, trace[::-1])

    while queue:
        state = queue.popleft()
        before, clients = state
        boards.add(before)
        for i, op, kind, after, board in transitions(state, commands, split):
            counts[kind] += 1
            event = f"w{i + 1} {kind} {op.describe()}"
            if kind in ("commit", "reject"):
                if any(conflict(a, b) for a, b in combinations(board, 2)):
                    fail("simultaneous ownership overlap", state, event)
                expected, error = serial(before, op)
                if expected != board or bool(error) != (kind == "reject"):
                    fail("outcome differs from serial contract", state, event)
            updated = list(clients)
            updated[i] = after
            target = (board, tuple(updated))
            if target not in parents:
                parents[target] = state, event
                queue.append(target)
    if boards != set(legal_boards(commands)):
        raise AssertionError("scheduler did not reach exactly the legal subsets")
    return dict(boards=len(boards), states=len(parents), transitions=sum(counts.values()),
                blocked=counts["blocked"], rollbacks=counts["rollback"],
                commits=counts["commit"], rejected=counts["reject"])


def negative_control():
    race = (Call("blue", "Hull", ("ship",)), Call("red", "Port", ("ship/port",)))
    try:
        explore(race, split=True)
    except Counterexample as exc:
        if "overlap" not in str(exc):
            raise
        return dict(reason=str(exc), trace=exc.trace)
    raise AssertionError("broken protocol incorrectly passed")
