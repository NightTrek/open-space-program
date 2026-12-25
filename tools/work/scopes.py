"""Repository write scopes shared by work planning and claim coordination."""
from pathlib import PurePosixPath


def components(raw):
    """Match the repository's existing literal POSIX scope semantics."""
    path = PurePosixPath(raw)
    if path.is_absolute() or ".." in path.parts or not path.parts or "\\" in raw:
        raise ValueError(f"invalid scope {raw}")
    return path.parts


def overlap(left, right):
    """Reference comparison for two small path lists and diagnostic output."""
    for x in map(PurePosixPath, left):
        for y in map(PurePosixPath, right):
            if x == y or x in y.parents or y in x.parents:
                return x, y
    return None


class ScopeIndex:
    """A path-component trie. Entries store the original writer and spelling.

    Distinct siblings are disjoint. A lookup returns writers at each ancestor
    plus writers under the requested path. No scan of unrelated scopes.
    """
    __slots__ = ("children", "writers")

    def __init__(self):
        self.children = {}
        self.writers = {}

    def add(self, owner, raw, *, supersede=False):
        node = self
        for component in components(raw):
            child = node.children.get(component)
            if child is None:
                child = node.children[component] = ScopeIndex()
            node = child
        if supersede:
            # Valid only after establishing precedence over every covered writer.
            node.children.clear()
            node.writers.clear()
        node.writers[owner] = raw

    def overlaps(self, raw):
        node = self
        for component in components(raw):
            yield from node.writers.items()
            node = node.children.get(component)
            if node is None:
                return
        stack = [node]
        while stack:
            node = stack.pop()
            yield from node.writers.items()
            stack.extend(node.children.values())

    def affected(self, paths):
        return {key for raw in paths for key, _ in self.overlaps(raw)}

    @classmethod
    def from_records(cls, records):
        index = cls()
        for key, record in records.items():
            for raw in record["paths"]:
                index.add(key, raw)
        return index
