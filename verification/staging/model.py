"""Finite labelled-tree explorer and independent staging oracle. IDs start at 1."""
from itertools import combinations, product


def components(parent, cuts):
    """Undirected connectivity after deleting all specified edges at once."""
    groups = {v: {v} for v in parent}
    for v, above in parent.items():
        if above and v not in cuts:
            merged = groups[v] | groups[above]
            for member in merged:
                groups[member] = merged
    return {v: groups[v] for v in parent if not parent[v] or v in cuts}


def depths(parent):
    """Return no depths for a cycle. The caller supplies exactly one root."""
    level = {0: -1}
    while len(level) <= len(parent):
        previous = len(level)
        for v, p in parent.items():
            if p in level:
                level[v] = level[p] + 1
        if previous == len(level):
            return {}
    del level[0]
    return level


def trees(size):
    # Every child has n possible values: the sentinel or any other vertex.
    ids = range(1, size + 1)
    choices = [[0] + [v for v in ids if v != child] for child in ids]
    for values in product(*choices):
        if values.count(0) == 1:
            parent = dict(zip(ids, values))
            level = depths(parent)
            if level:
                yield parent, level


def release(root, links, ordered):
    """Operational model. The same original child index serves every cut."""
    live = set(links)
    bodies = {}
    for cut in ordered:
        branch = [cut]
        for vertex in branch:
            branch.extend(child for child in links[vertex] if child in live)
        live.difference_update(branch)
        bodies[cut] = set(branch)
        if len(branch) != len(bodies[cut]):
            raise ValueError(f"Duplicate within branch {cut}: {branch}")
    bodies[root] = live
    return bodies


def explore(through):
    if through < 1:
        raise ValueError("A rooted tree needs at least one part.")
    counts = dict(through=through, trees=0, cut_sets=0, releases=0)
    for n in range(1, through + 1):
        tree_count = case_count = 0
        for parent, level in trees(n):
            tree_count += 1
            links = {v: [] for v in parent}
            for child, above in parent.items():
                if above:
                    links[above].append(child)
            ordered = sorted(parent, key=lambda v: (-level[v], v))
            root = ordered.pop()
            for length in range(n):
                for cuts in combinations(ordered, length):
                    actual = release(root, links, cuts)
                    expected = components(parent, cuts)
                    if actual != expected or sum(map(len, actual.values())) != n:
                        raise ValueError(f"{parent=} {cuts=} {expected=} {actual=}")
                    case_count += 1
                    counts["releases"] += length
        # Independently check coverage by Cayley's formula times root choices.
        if tree_count != n ** (n - 1) or case_count != tree_count * 2 ** (n - 1):
            raise ValueError(f"Incomplete exploration at {n=} {tree_count=} {case_count=}")
        counts["trees"] += tree_count
        counts["cut_sets"] += case_count
    return counts
