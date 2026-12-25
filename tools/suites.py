"""Data-only test declarations and allocation of whole journeys to CI shards."""
from __future__ import annotations

from dataclasses import dataclass
import hashlib
import heapq
import json
import math
import ntpath
from pathlib import Path, PurePosixPath, PureWindowsPath
import re
from types import MappingProxyType
from typing import Iterable


def _unique_pairs(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key {key!r}")
        result[key] = value
    return result


def _invalid_constant(name):
    raise ValueError(f"{name} is not valid JSON")


def _finite_number(text):
    value = float(text)
    if not math.isfinite(value):
        raise ValueError("number is outside the finite report range")
    return value


def decode_json(text: str):
    try:
        return json.loads(text, object_pairs_hook=_unique_pairs, parse_float=_finite_number,
                          parse_constant=_invalid_constant)
    except RecursionError as exc:
        raise ValueError("JSON document cannot be decoded") from exc


def read_json(path: Path):
    try:
        return decode_json(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise ValueError(f"{path}: {exc}") from exc


def _name(value, label: str) -> str:
    if not isinstance(value, str) or not re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9._-]*", value):
        raise ValueError(f"invalid {label} {value!r}")
    return value


def _relative(value, suffix: str) -> str:
    # pathlib deprecated is_reserved in 3.13 when ntpath gained isreserved.
    reserved = getattr(ntpath, "isreserved", lambda part: PureWindowsPath(part).is_reserved())
    if (not isinstance(value, str) or re.search(r'[\\:<>"|?*\x00-\x1f]', value)
            or PurePosixPath(value).is_absolute() or PureWindowsPath(value).drive
            or any(reserved(bit) for bit in value.split("/"))
            or any(bit in ("", ".", "..") or bit != bit.rstrip(" .") for bit in value.split("/"))
            or PurePosixPath(value).suffix != suffix):
        raise ValueError(f"expected a relative {suffix} path, got {value!r}")
    return value


def source_file(root: Path, script: str, *, must_exist: bool = True) -> Path:
    """Resolve declarations only beneath tests/. Never interpret a shell string."""
    path = root / _relative(script, ".gd")
    try:
        local = path.resolve().is_relative_to(root.resolve())
    except (OSError, RuntimeError) as exc:
        raise ValueError(f"unresolvable test script {script!r}") from exc
    if not local:
        raise ValueError(f"script escapes {root}: {script!r}")
    if must_exist and not path.is_file():
        raise ValueError(f"missing test script {path}")
    return path


@dataclass(frozen=True, slots=True)
class Phase:
    name: str
    minimum: int
    order: int | None


@dataclass(frozen=True, slots=True)
class Screenshot:
    case: str
    filename: str
    preview: bool


@dataclass(frozen=True, slots=True)
class Suite:
    name: str
    script: str
    phases: tuple[Phase, ...]
    evidence: frozenset[str]
    images: tuple[Screenshot, ...]
    manifest: str

    @property
    def load(self) -> int:
        return sum(phase.minimum for phase in self.phases)


def _phases(rows, order) -> tuple[Phase, ...]:
    if not isinstance(rows, list) or not rows:
        raise ValueError("phases must be a nonempty array")
    if order is not None and type(order) is not int:
        raise ValueError("order must be an integer")
    result = []
    for index, row in enumerate(rows):
        if not isinstance(row, dict) or set(row) - {"id", "checks", "order"}:
            raise ValueError(f"invalid phase {index + 1}")
        name = _name(row.get("id"), "phase id")
        minimum = row.get("checks")
        if type(minimum) is not int or minimum <= 0:
            raise ValueError(f"{name}: checks must be a positive integer")
        rank = row.get("order", None if order is None else order + index)
        if rank is not None and type(rank) is not int:
            raise ValueError(f"{name}: order must be an integer")
        if result and (rank is None) != (result[-1].order is None):
            raise ValueError(f"{name}: specify a suite order when using phase order")
        if result and rank is not None and result[-1].order > rank:
            raise ValueError(f"{name}: report order reverses the declared journey")
        result.append(Phase(name, minimum, rank))
    return tuple(result)


def _suite(raw, manifest: str) -> Suite:
    fields = {"suite", "script", "phases", "order", "rendered", "screenshots", "previews"}
    if not isinstance(raw, dict):
        raise ValueError("expected a suite object")
    if unknown := set(raw) - fields:
        raise ValueError(f"unknown suite fields {sorted(unknown)}")
    name = _name(raw.get("suite"), "suite name")
    if name == "all":
        raise ValueError("all identifies a full report")
    script = _relative(raw.get("script"), ".gd")
    phases = _phases(raw.get("phases"), raw.get("order"))
    raw_ids = raw.get("rendered", [])
    if not isinstance(raw_ids, list):
        raise ValueError("rendered must list case IDs")
    ids = list(raw_ids)
    images = []
    for key in ("screenshots", "previews"):
        mapping = raw.get(key, {})
        if not isinstance(mapping, dict):
            raise ValueError(f"{key} must map case IDs to PNG names")
        for case, filename in mapping.items():
            _relative(filename, ".png")
            if "/" in filename:
                raise ValueError(f"{key}: expected a PNG basename, got {filename!r}")
            ids.append(case)
            images.append(Screenshot(case, filename, key == "previews"))
    if any(not isinstance(case, str) or not case.strip() for case in ids):
        raise ValueError("expected nonempty rendered case IDs")
    if len(set(ids)) != len(ids):
        raise ValueError("duplicate rendered case ID")
    return Suite(name, script, phases, frozenset(ids), tuple(images), manifest)


@dataclass(frozen=True, slots=True)
class Shard:
    number: int
    total: int

    def __post_init__(self):
        if type(self.number) is not int or type(self.total) is not int or not 1 <= self.number <= self.total:
            raise ValueError("use a 1-based shard N/M, with 1 <= N <= M")

    @classmethod
    def parse(cls, text: str) -> Shard:
        if not re.fullmatch(r"[0-9]+/[0-9]+", text):
            raise ValueError("expected shard N/M")
        index, total = text.split("/")
        return cls(int(index), int(total))

    def record(self) -> dict:
        return {"number": self.number, "total": self.total}


class Registry:
    """Immutable names, execution order, rendered evidence and manifest revision."""

    @classmethod
    def read(cls, tests: Path, *, must_exist: bool = True) -> Registry:
        directory = tests / "suites"
        if tests.is_symlink() or directory.is_symlink() or not directory.is_dir():
            raise ValueError(f"{directory}: expected a suite directory")
        declarations = []
        digest = hashlib.sha256()
        for path in sorted(directory.rglob("*.json")):
            if path.is_symlink() or not path.is_file() or not path.resolve().is_relative_to(directory.resolve()):
                raise ValueError(f"{path}: expected a local manifest")
            manifest = path.relative_to(directory).as_posix()
            raw = read_json(path)
            try:
                entry = _suite(raw, manifest)
                source_file(tests, entry.script, must_exist=must_exist)
            except ValueError as exc:
                raise ValueError(f"{path}: {exc}") from exc
            declarations.append(entry)
            digest.update(json.dumps([manifest, raw], sort_keys=True, separators=(",", ":")).encode())
        if not declarations:
            raise ValueError(f"{directory}: no registered suites")
        return cls(declarations, digest.hexdigest())

    def __init__(self, suites: Iterable[Suite], revision: str):
        owners = {}

        def claim(kind: str, key: str, suite: Suite):
            previous = owners.get((kind, key))
            if previous is not None:
                raise ValueError(f"{suite.manifest}: duplicate {kind} {key!r}, already in {previous}")
            owners[kind, key] = suite.manifest

        index, lookup, phased = {}, {}, []
        for suite in suites:
            claim("suite", suite.name.casefold(), suite)
            claim("script", suite.script.casefold(), suite)
            for image in suite.images:
                claim("screenshot", image.filename.casefold(), suite)
            for case in sorted(suite.evidence):
                claim("rendered case", case, suite)
            index[suite.name] = suite
            for phase in suite.phases:
                claim("phase", phase.name, suite)
                lookup[phase.name] = suite.name
                phased.append(phase)
        # Existing reports keep their historical positions. New declarations need
        # no central slot allocation. Equal keys retain manifest and array order.
        phased.sort(key=lambda p: (p.order is None, p.order or 0))
        self.revision = revision
        self.phases = MappingProxyType({p.name: p.minimum for p in phased})
        self.owner = MappingProxyType(lookup)
        self.suites = MappingProxyType({lookup[p.name]: index[lookup[p.name]] for p in phased})

    def allocate(self, total: int) -> dict[str, int]:
        """Place the heaviest journeys first. Ties use stable suite and shard IDs."""
        Shard(1, total)
        lanes = [(0, i + 1) for i in range(min(total, len(self.suites)))]
        assigned = {}
        for suite in sorted(self.suites.values(), key=lambda s: (-s.load, s.name)):
            weight, i = heapq.heappop(lanes)
            assigned[suite.name] = i
            heapq.heappush(lanes, (weight + suite.load, i))
        return assigned

    def select(self, name: str | None = None, shard: Shard | None = None) -> dict[str, int]:
        if name is not None:
            if shard is not None:
                raise ValueError("choose a single suite or a shard")
            if name not in self.suites:
                raise ValueError(f"No test suite named {name}")
            return {p.name: p.minimum for p in self.suites[name].phases}
        if shard is None:
            return dict(self.phases)
        lanes = self.allocate(shard.total)
        return {key: n for key, n in self.phases.items() if lanes[self.owner[key]] == shard.number}

    def partition(self, total: int) -> dict[int, dict[str, int]]:
        """Allocate once when checking many reports. Empty lanes need no storage."""
        lanes = self.allocate(total)
        partitions = {}
        for key, minimum in self.phases.items():
            partitions.setdefault(lanes[self.owner[key]], {})[key] = minimum
        return partitions

    def journeys(self, phases: Iterable[str]) -> dict[str, list[str]]:
        groups = {}
        for name in phases:
            groups.setdefault(self.owner[name], []).append(name)
        return groups
