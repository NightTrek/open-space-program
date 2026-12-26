"""Compare two trusted test-registry snapshots without running the game."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any

from suites import Registry


def _registry_record(registry: Registry) -> dict[str, Any]:
    suites = {}
    for name, suite in registry.suites.items():
        suites[name] = {
            "manifest": suite.manifest,
            "script": suite.script,
            "phases": [
                {"id": phase.name, "checks": phase.minimum, "order": phase.order}
                for phase in suite.phases
            ],
            "evidence": sorted(suite.evidence),
            "screenshots": [
                {"case": image.case, "filename": image.filename, "preview": image.preview}
                for image in suite.images
            ],
        }
    return {"revision": registry.revision, "suites": suites}


def _export_record(path: Path) -> dict[str, Any]:
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise ValueError(f"{path}: cannot read registry export: {exc}") from exc
    if not isinstance(raw, dict) or not isinstance(raw.get("suites"), dict):
        raise ValueError(f"{path}: expected an object with a suites mapping")
    suites = {}
    for name, value in raw["suites"].items():
        if not isinstance(name, str) or not isinstance(value, dict):
            raise ValueError(f"{path}: invalid suite entry {name!r}")
        required = {"manifest", "script", "phases", "rendered", "screenshots"}
        if not required <= value.keys():
            missing = sorted(required - value.keys())
            raise ValueError(f"{path}: suite {name!r} is missing {missing}")
        phases = value["phases"]
        if not isinstance(phases, dict):
            raise ValueError(f"{path}: suite {name!r} phases must be an object")
        suites[name] = {
            "manifest": value["manifest"],
            "script": value["script"],
            "phases": [
                {"id": phase, "checks": checks, "order": None}
                for phase, checks in phases.items()
            ],
            "evidence": sorted(value["rendered"]),
            "screenshots": [
                {"case": case, "filename": filename, "preview": False}
                for case, filename in value["screenshots"].items()
            ],
        }
    return {"revision": raw.get("registry"), "suites": suites}


def load_snapshot(source: str | Path) -> dict[str, Any]:
    path = Path(source)
    if path.is_dir():
        return _registry_record(Registry.read(path, must_exist=True))
    if path.is_file():
        return _export_record(path)
    raise ValueError(f"{path}: expected a tests directory or JSON export")


def _differences(before: dict[str, Any], after: dict[str, Any]) -> list[str]:
    return [key for key in ("manifest", "script", "phases", "evidence", "screenshots")
            if before.get(key) != after.get(key)]


def compare(before: dict[str, Any], after: dict[str, Any]) -> dict[str, Any]:
    old = before["suites"]
    new = after["suites"]
    added = sorted(set(new) - set(old))
    removed = sorted(set(old) - set(new))
    changed = []
    for name in sorted(set(old) & set(new)):
        differences = _differences(old[name], new[name])
        if differences:
            changed.append({
                "suite": name,
                "differences": differences,
                "before": old[name],
                "after": new[name],
            })
    return {
        "before_revision": before.get("revision"),
        "after_revision": after.get("revision"),
        "identical": not added and not removed and not changed,
        "added": added,
        "removed": removed,
        "changed": changed,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", help="older tests directory or JSON export")
    parser.add_argument("after", help="newer tests directory or JSON export")
    options = parser.parse_args(argv)
    try:
        result = compare(load_snapshot(options.before), load_snapshot(options.after))
    except ValueError as exc:
        parser.error(str(exc))
    print(json.dumps(result, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
