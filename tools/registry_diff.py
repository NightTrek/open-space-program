"""Compare trusted test registries without running the game.

Use tests directories for full capture details. With --list-suites exports,
unresolved lists equal counts whose underlying IDs or files cannot be compared.
An identical result requires matching trusted revisions and visible declarations.
Without a revision, the export cannot establish the omitted phase ranks.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys
from typing import Any

from suites import Registry, read_json


def _registry_record(registry: Registry) -> dict[str, Any]:
    suites = {}
    for name, suite in registry.suites.items():
        evidence = sorted(suite.evidence)
        screenshots = [
            {"case": image.case, "filename": image.filename, "preview": image.preview}
            for image in sorted(suite.images, key=lambda image: image.case)
        ]
        suites[name] = {
            "manifest": suite.manifest,
            "script": suite.script,
            "phases": [
                {"id": phase.name, "checks": phase.minimum, "order": phase.order}
                for phase in suite.phases
            ],
            "evidence": evidence,
            "evidence_count": len(evidence),
            "screenshots": screenshots,
            "screenshots_count": len(screenshots),
        }
    return {"revision": registry.revision, "suites": suites, "has_phase_order": True}


def _export_record(path: Path) -> dict[str, Any]:
    raw = read_json(path)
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
        if (not isinstance(value["manifest"], str) or not value["manifest"].strip()
                or not isinstance(value["script"], str) or not value["script"].strip()):
            raise ValueError(f"{path}: suite {name!r} manifest and script must be nonempty strings")
        phases = value["phases"]
        if not isinstance(phases, dict):
            raise ValueError(f"{path}: suite {name!r} phases must be an object")
        if any(not isinstance(phase, str) or not phase.strip()
               or type(checks) is not int or checks < 0
               for phase, checks in phases.items()):
            raise ValueError(f"{path}: suite {name!r} phases must map names to nonnegative counts")
        rendered = value["rendered"]
        if type(rendered) is int:
            if rendered < 0:
                raise ValueError(f"{path}: suite {name!r} rendered count must be nonnegative")
            evidence = None
            evidence_count = rendered
        elif isinstance(rendered, list):
            if any(not isinstance(case, str) or not case.strip() for case in rendered):
                raise ValueError(f"{path}: suite {name!r} rendered must contain nonempty case IDs")
            evidence = sorted(set(rendered))
            if len(evidence) != len(rendered):
                raise ValueError(f"{path}: suite {name!r} rendered contains duplicate case IDs")
            evidence_count = len(evidence)
        else:
            raise ValueError(f"{path}: suite {name!r} rendered must be a list or nonnegative count")
        screenshots = value["screenshots"]
        if type(screenshots) is int:
            if screenshots < 0:
                raise ValueError(f"{path}: suite {name!r} screenshots count must be nonnegative")
            screenshot_rows = None
            screenshot_count = screenshots
        elif isinstance(screenshots, dict):
            if any(not isinstance(case, str) or not isinstance(filename, str)
                   for case, filename in screenshots.items()):
                raise ValueError(f"{path}: suite {name!r} screenshots must map strings to filenames")
            screenshot_rows = [
                {"case": case, "filename": filename, "preview": False}
                for case, filename in sorted(screenshots.items())
            ]
            screenshot_count = len(screenshot_rows)
        else:
            raise ValueError(f"{path}: suite {name!r} screenshots must be a mapping or nonnegative count")
        suites[name] = {
            "manifest": value["manifest"],
            "script": value["script"],
            "phases": [
                {"id": phase, "checks": checks, "order": None}
                for phase, checks in phases.items()
            ],
            "evidence": evidence,
            "evidence_count": evidence_count,
            "screenshots": screenshot_rows,
            "screenshots_count": screenshot_count,
        }
    return {"revision": raw.get("registry"), "suites": suites}


def load_snapshot(source: str | Path) -> dict[str, Any]:
    path = Path(source)
    if path.is_dir():
        return _registry_record(Registry.read(path, must_exist=True))
    if path.is_file():
        return _export_record(path)
    raise ValueError(f"{path}: expected a tests directory or JSON export")


def _phase_signature(phases: list[dict[str, Any]], compare_order: bool) -> list[tuple[Any, ...]]:
    """Keep sequence and check counts. Only directory pairs expose both declared ranks."""
    keys = ("id", "checks", "order") if compare_order else ("id", "checks")
    return [tuple(phase[key] for key in keys) for phase in phases]


def _collection_changed(before: dict[str, Any], after: dict[str, Any], name: str) -> bool:
    detailed_before = before.get(name)
    detailed_after = after.get(name)
    if detailed_before is not None and detailed_after is not None:
        return detailed_before != detailed_after
    return before.get(f"{name}_count") != after.get(f"{name}_count")


def _differences(before: dict[str, Any], after: dict[str, Any], *, compare_order: bool) -> list[str]:
    differences = []
    if before.get("manifest") != after.get("manifest"):
        differences.append("manifest")
    if before.get("script") != after.get("script"):
        differences.append("script")
    if _phase_signature(before["phases"], compare_order) != _phase_signature(after["phases"], compare_order):
        differences.append("phases")
    if _collection_changed(before, after, "evidence"):
        differences.append("evidence")
    if _collection_changed(before, after, "screenshots"):
        differences.append("screenshots")
    return differences


def compare(before: dict[str, Any], after: dict[str, Any]) -> dict[str, Any]:
    old = before["suites"]
    new = after["suites"]
    added = sorted(set(new) - set(old))
    removed = sorted(set(old) - set(new))
    revisions = before.get("revision"), after.get("revision")
    known = all(isinstance(value, str) and value.strip() for value in revisions)
    revision_changed = revisions[0] != revisions[1] if known else None
    compare_order = bool(before.get("has_phase_order") and after.get("has_phase_order"))
    changed = []
    unresolved = []
    for name in sorted(set(old) & set(new)):
        left, right = old[name], new[name]
        differences = _differences(left, right, compare_order=compare_order)
        if differences:
            changed.append({
                "suite": name,
                "differences": differences,
                "before": old[name],
                "after": new[name],
            })
        # A matching trusted registry digest covers the declarations omitted
        # by --list-suites. Otherwise only unequal counts or two detailed
        # records establish a change. Zero counts leave no hidden names.
        if revision_changed is not False:
            missing = [key for key in ("evidence", "screenshots")
                       if key not in differences and left[f"{key}_count"] > 0
                       and (left[key] is None or right[key] is None)]
            if missing:
                unresolved.append({"suite": name, "fields": missing})
    return {
        "before_revision": before.get("revision"),
        "after_revision": after.get("revision"),
        "revision_changed": revision_changed,
        "identical": revision_changed is False and not (added or removed or changed),
        "unresolved": unresolved,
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
