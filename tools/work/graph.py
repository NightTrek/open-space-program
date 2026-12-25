"""Plan work from dependencies and literal write scopes, independently of storage."""
from collections.abc import Mapping
from graphlib import CycleError, TopologicalSorter

from work.scopes import ScopeIndex


class Prerequisites(Mapping):
    """Compute full ancestry only when a caller asks for it.

    A long dependency chain has quadratic total ancestry, even though its
    direct links fit in linear space. Ready and summary queries need only one
    boolean per task. A detailed status can still request every missing edge.
    """

    def __init__(self, tasks):
        self.parents = {key: tuple(task["needs"]) for key, task in tasks.items()}
        for key, needs in self.parents.items():
            for parent in needs:
                if parent not in self.parents:
                    raise ValueError(f"{key}: missing dependency {parent}")
        try:
            self.order = tuple(TopologicalSorter(self.parents).static_order())
        except CycleError as error:
            raise ValueError(f"cycle: {' -> '.join(error.args[1])}") from error
        self.rank = {key: n for n, key in enumerate(self.order)}

    def __iter__(self):
        return iter(self.parents)

    def __len__(self):
        return len(self.parents)

    def __getitem__(self, key):
        seen = set()
        stack = list(self.parents[key])
        while stack:
            parent = stack.pop()
            if parent not in seen:
                seen.add(parent)
                stack.extend(self.parents[parent])
        return seen

    def unblocked(self, done):
        """A recorded child cannot hide a missing earlier prerequisite."""
        ready = set()
        for key in self.order:
            if all(parent in done and parent in ready for parent in self.parents[key]):
                ready.add(key)
        return ready

    def _unordered_writer(self, key, writers):
        # A previous writer on a conflicting path must be reachable through
        # this task's parents. No other tasks require a reachability query.
        if not writers:
            return None
        remaining = writers.keys() - set(self.parents[key])
        if not remaining:
            return None
        oldest = min(self.rank[w] for w in remaining)
        stack = list(self.parents[key])
        seen = set()
        while stack and remaining:
            parent = stack.pop()
            if parent in seen or self.rank[parent] < oldest:
                continue
            remaining.discard(parent)
            seen.add(parent)
            stack.extend(self.parents[parent])
        return min(remaining, key=self.rank.get, default=None)

    def validate_scopes(self, tasks):
        # In topological order, replacing a covered writer is safe because
        # every future overlap with it will also overlap its successor. A
        # narrower write keeps ancestor scopes for sibling paths.
        index = ScopeIndex()
        for key in self.order:
            paths = tasks[key]["paths"]
            try:
                writers = {prior: (old, raw) for raw in paths
                           for prior, old in index.overlaps(raw)}
            except ValueError as error:
                raise ValueError(f"{key}: {error}") from error
            conflict = self._unordered_writer(key, writers)
            if conflict is not None:
                old, raw = writers[conflict]
                raise ValueError(f"overlap: {conflict} {old} and {key} {raw}")
            for path in paths:
                index.add(key, path, supersede=True)


def validate(tasks, goals):
    by_id = {task["id"]: task for task in tasks}
    if len(by_id) != len(tasks) or not tasks:
        raise ValueError("empty or duplicate task list")
    known = {}
    for key, entry in by_id.items():
        goal = entry["goal"]
        if goal not in known:
            known[goal] = goal in goals
        if not known[goal] or not entry["accept"].strip() or not entry["paths"]:
            raise ValueError(f"{key}: missing requirement, evidence or scope")
    prior = Prerequisites(by_id)
    prior.validate_scopes(by_id)
    return prior


def recorded(task):
    """Summarize evidence. The command field is inert, even for an untrusted PR."""
    evidence = task.get("evidence")
    return (task.get("status") == "done" and isinstance(evidence, dict)
            and all(isinstance(evidence.get(k), str) and evidence[k].strip()
                    for k in ("revision", "command", "result")))
