"""Inspect bounded contexts, actual dependencies and change impact without loading game code."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import posixpath
import re
import sys

from work.scopes import ScopeIndex


# Look only for static resource references. Code in a PR is never imported.
SOURCE = re.compile(r'''(?x)
      \#[^\n]*
    | """[\s\S]*?""" | \x27\x27\x27[\s\S]*?\x27\x27\x27
    | "(?:\\.|[^"\\])*" | '(?:\\.|[^'\\])*'
    | (?: \b(?:preload|load)\s*\(\s* | \bextends\s+ | \bpath\s*=\s* )
        ["'] res:// (?P<path>[^"'\n]+) ["']
''')


SHADERS = {".gdshader", ".gdshaderinc"}
RESOURCE_SOURCES = {".gd", ".tscn", ".tres"} | SHADERS
SHADER_TOKENS = re.compile(r'"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*[\s\S]*?(?:\*/|\Z)')
INCLUDES = re.compile(r'^[ \t]*#[ \t]*include[ \t]*"([^"\r\n]+)"', re.MULTILINE)


def shader_references(text, source):
    """Trace the static include graph without evaluating preprocessor conditions."""
    # Keep quoted paths intact. The double slash in res:// is part of the name.
    def strip(match):
        value = match[0]
        if value.startswith('"'):
            return value
        return " " + "\n" * value.count("\n")

    for path in INCLUDES.findall(SHADER_TOKENS.sub(strip, text)):
        if path.startswith("res://"):
            yield path.removeprefix("res://")
        else:
            yield posixpath.normpath(posixpath.join(posixpath.dirname(source), path))


def references(text, source=""):
    if Path(source).suffix in SHADERS:
        yield from shader_references(text, source)
        return
    for match in SOURCE.finditer(text):
        if match["path"]:
            yield match["path"]


def reachable(graph, start):
    visited = set()
    stack = list(start)
    while stack:
        node = stack.pop()
        if node not in visited:
            visited.add(node)
            stack.extend(graph.get(node, ()))
    return visited


def reverse(graph):
    result = defaultdict(set)
    for consumer, dependencies in graph.items():
        for target in dependencies:
            result[target].add(consumer)
    return result


def cycles(graph):
    """Report each group of mutually dependent contexts once."""
    # Iterative depth-first postorder, then components in the transpose.
    visited, order = set(), []
    for node in graph:
        stack = [(node, False)]
        while stack:
            key, finished = stack.pop()
            if finished:
                order.append(key)
            elif key not in visited:
                visited.add(key)
                stack.append((key, True))
                stack.extend((child, False) for child in graph.get(key, ()))
    transposed = reverse(graph)
    groups = []
    remaining = set(order)
    for key in reversed(order):
        if key not in remaining:
            continue
        group, pending = set(), [key]
        while pending:
            current = pending.pop()
            if current in remaining:
                remaining.remove(current)
                group.add(current)
                pending.extend(transposed[current])
        if len(group) > 1:
            groups.append(sorted(group))
    return sorted(groups)


def descriptions(root):
    for path in sorted((root / "contexts").rglob("*.json")):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            for key in ("name", "owns", "terms", "scopes", "api", "consumes", "suites"):
                if key not in data:
                    raise ValueError(f"missing {key}")
            yield path, data
        except (ValueError, KeyError, TypeError) as error:
            raise ValueError(f"{path.name}: {error}") from error


class Project:
    def __init__(self, root):
        self.contexts = {}
        self.scopes = ScopeIndex()
        self.impacts = ScopeIndex()
        self.registered = set()
        self.paths = set()
        self.assignments = {}
        self.imports = set()
        self.upstream = defaultdict(set)
        self.domain = defaultdict(set)
        self._catalogue(root)
        self._inspect(root)
        self.consumers = reverse(self.upstream)

    def _catalogue(self, root):
        for path, data in descriptions(root):
            key = path.stem
            if key in self.contexts:
                raise ValueError(f"Duplicate context {key}")
            self.contexts[key] = data
            self.impacts.add(key, path.relative_to(root).as_posix())
            for scopes in data["scopes"].values():
                for scope in scopes:
                    self.scopes.add(key, scope)
                    self.impacts.add(key, scope)
            for suite in data["suites"]:
                self.impacts.add(key, f"tests/{suite}.gd")
        for key, data in self.contexts.items():
            external = data["consumes"].keys() & self.contexts.keys()
            self.upstream[key].update(external)
            self.domain[key].update(external)
        # Match independently registered test files regardless of their folder.
        suites = defaultdict(set)
        for key, data in self.contexts.items():
            for suite in data["suites"]:
                suites[suite].add(key)
        for path in sorted((root / "tests/suites").rglob("*.json")):
            entry = json.loads(path.read_text(encoding="utf-8"))
            self.registered.add(entry["suite"])
            for key in suites.get(entry["suite"], ()):
                self.impacts.add(key, path.relative_to(root).as_posix())
                self.impacts.add(key, "tests/" + entry["script"])

    def _inspect(self, root):
        for tree in ("core", "client"):
            for path in sorted((root / tree).rglob("*")):
                if path.suffix not in RESOURCE_SOURCES or not path.is_file():
                    continue
                source = path.relative_to(root).as_posix()
                self.paths.add(source)
                self.assignments[source] = sorted(self.scopes.affected([source]))
                for resource in references(path.read_text(encoding="utf-8"), source):
                    if resource.startswith(("core/", "client/")):
                        self.imports.add((source, resource))
        for source, resource in sorted(self.imports):
            for consumer in self.assignments[source]:
                for producer in self.assignments.get(resource, []):
                    if producer == consumer:
                        continue
                    self.upstream[consumer].add(producer)
                    if source.startswith("core/") and resource.startswith("core/"):
                        self.domain[consumer].add(producer)

    def show(self, key):
        if key not in self.contexts:
            raise ValueError(f"Unknown context {key}")
        return {"id": key, **self.contexts[key],
                "upstream": sorted(self.upstream[key]), "downstream": sorted(self.consumers[key])}

    def impact(self, paths):
        direct, unassigned = set(), set()
        for path in paths:
            targets = self.impacts.affected([path])
            if not targets:
                unassigned.add(path)
            direct.update(targets)
        affected = reachable(self.consumers, direct)
        suites = {suite for key in affected for suite in self.contexts[key]["suites"]}
        return {"direct": sorted(direct), "downstream": sorted(affected - direct),
                "suites": sorted(suites), "unassigned": sorted(unassigned)}

    def audit(self):
        missing, unknown, internal, leaks = [], [], [], []
        described = {suite for data in self.contexts.values() for suite in data["suites"]}
        for key, description in self.contexts.items():
            missing.extend([key, path] for path in description["api"]
                           if key not in self.assignments.get(path, ()))
            unknown.extend([key, target] for target in description["consumes"] if target not in self.contexts)
        for source, resource in sorted(self.imports):
            if source.startswith("core/") and resource.startswith("client/"):
                leaks.append([source, resource])
            for owner in self.assignments.get(resource, ()):
                if owner in self.assignments[source]:
                    continue
                if resource.startswith("core/") and resource not in self.contexts[owner]["api"]:
                    internal.append([source, resource])
        return {
            "contexts": len(self.contexts), "resources": len(self.paths), "imports": len(self.imports),
            "unassigned": sorted(path for path, keys in self.assignments.items() if not keys),
            "ambiguous": {path: ids for path, ids in self.assignments.items() if len(ids) > 1},
            "unknown_contexts": sorted(unknown), "missing_api": sorted(missing),
            "unregistered_suites": sorted(described - self.registered),
            "unassigned_suites": sorted(self.registered - described),
            "missing_resources": [[a, b] for a, b in sorted(self.imports) if b not in self.paths],
            "presentation_leaks": leaks, "cycles": cycles(self.domain), "internal_reads": internal,
        }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command")
    sub.add_parser("list")
    sub.add_parser("audit", help="Advisory architecture findings")
    sub.add_parser("show").add_argument("context")
    change = sub.add_parser("impact")
    change.add_argument("paths", nargs="*")
    change.add_argument("--stdin0", action="store_true", help="Include NUL-separated paths from standard input")
    args = parser.parse_args()
    try:
        project = Project(Path(__file__).resolve().parents[1])
        if args.command == "show":
            data = project.show(args.context)
        elif args.command == "audit":
            data = project.audit()
        elif args.command == "impact":
            paths = args.paths
            if args.stdin0:
                paths.extend(p for p in sys.stdin.read().split("\0") if p)
            data = project.impact(paths)
        else:
            data = {key: entry["owns"] for key, entry in project.contexts.items()}
        print(json.dumps(data, ensure_ascii=False, indent=2))
    except (OSError, KeyError, ValueError, TypeError) as error:
        parser.exit(1, f"Unable to read the context map. {error}\n")


if __name__ == "__main__":
    main()
