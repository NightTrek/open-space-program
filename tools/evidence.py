"""Report validation, screenshot custody and offline assembly of CI evidence."""
from __future__ import annotations

from collections import Counter, defaultdict
import hashlib
import json
import math
from pathlib import Path
import re
import struct
import tempfile
import zlib

from suites import Registry, Shard, Suite, read_json


def write_bytes(path: Path, data: bytes):
    """Replace one completed artifact without following a previous file symlink."""
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temp = Path(handle.name)
        try:
            handle.write(data)
        except BaseException:
            handle.close()
            temp.unlink(missing_ok=True)
            raise
    try:
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)


def _public_copy(report: dict, private_paths=()) -> dict:
    """Keep local paths, raw process logs and hardware identifiers out of artifacts."""
    roots = {str(path) for path in (*private_paths, Path.home(), Path.cwd()) if path != path.parent}
    roots = sorted(roots, key=len, reverse=True)
    # Keep a name= or --flag= prefix and match the path before replacing its root.
    quoted = re.compile(r"""
        (?P<quote>\\?['"])(?P<prefix>[\w.-]+=)?
        (?:
            # Raw Windows paths can end in a single separator. Keep an
            # escaped quote inside a word as part of the filename.
            (?:[a-zA-Z]:\\|\\\\)(?!\\)
            (?:\\(?P=quote)(?=\w)|(?!(?P=quote))[^\r\n])*
          | # TimeoutExpired uses repr, escaping quotes and backslashes.
            # A quoted //host/share can mix separators. Leave qualified URLs alone.
            (?=[a-zA-Z]:[\\/]|\\\\|/(?!/)|//[^\s/'"\\]+[\\/](?!(?P=quote)))
            (?:(?!(?P=quote))(?:\\.|[^\\\r\n]))*
        )(?P=quote)
    """, re.VERBOSE)
    private = re.compile(r"(?<![\w./:])(?:[a-zA-Z]:[\\/]|/(?!/))[^\s'\"]+")

    def redact(value):
        if isinstance(value, dict):
            # Distinct filenames can redact to the same key. Reserve literal keys
            # even if they occur later, including labels like "<local> (2)".
            result = {}
            copies = Counter()
            for key, item in value.items():
                name = base = redact(key)
                if name != key:
                    while name in value or name in result:
                        copies[base] += 1
                        name = f"{base} ({copies[base] + 1})"
                result[name] = redact(item)
            return result
        if isinstance(value, list):
            return [redact(item) for item in value]
        if isinstance(value, str) and ("/" in value or "\\" in value):
            value = quoted.sub(r"\g<quote>\g<prefix><local>\g<quote>", value)
            for root in roots:
                value = value.replace(root, "<local>")
            return private.sub("<local>", value)
        return value

    result = report.copy()
    result["errors"] = [{k: v for k, v in err.items() if k != "log"} if isinstance(err, dict) else err
                        for err in report.get("errors", [])]
    if "berth" in report:
        public = {"workload", "engine", "os", "display", "status", "reason", "renderer", "driver",
                  "resolution", "warmup_s", "duration_s", "frame_ms", "p50_ms", "p95_ms", "p99_ms",
                  "max_ms", "vsync_mode", "adapter"}
        record = result["berth"] = {k: v for k, v in report["berth"].items() if k in public}
        if "adapter" in record:
            record["adapter"] = bool(record["adapter"])
    return redact(result)


def save_report(path: Path, report: dict, *, private_paths=()):
    data = json.dumps(_public_copy(report, private_paths), indent=2, allow_nan=False) + "\n"
    write_bytes(path, data.encode("utf-8"))


def _png_info(raw: bytes, filename: str) -> dict:
    """Check PNG framing, dimensions, data presence and every chunk's CRC."""
    if raw[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"{filename}: missing PNG signature")
    cursor, width, height, image_bytes = 8, 0, 0, 0
    while cursor + 12 <= len(raw):
        length, kind = struct.unpack_from(">I4s", raw, cursor)
        end = cursor + 8 + length
        if end + 4 > len(raw):
            break
        if zlib.crc32(raw[cursor + 4:end]) != struct.unpack_from(">I", raw, end)[0]:
            raise ValueError(f"{filename}: damaged PNG chunk")
        if cursor == 8:
            if kind != b"IHDR" or length != 13:
                break
            width, height = struct.unpack_from(">II", raw, cursor + 8)
        elif kind == b"IDAT":
            image_bytes += length
        elif kind == b"IEND":
            if not (width and height and image_bytes and length == 0 and end + 4 == len(raw)):
                break
            return {"file": filename, "bytes": len(raw), "width": width, "height": height,
                    "sha256": hashlib.sha256(raw).hexdigest()}
        cursor = end + 4
    raise ValueError(f"{filename}: incomplete PNG evidence")


def _artifact(directory: Path, filename: str) -> bytes:
    path = directory / filename
    if directory.is_symlink() or path.is_symlink() or not path.is_file():
        raise ValueError(f"missing regular screenshot {filename}")
    return path.read_bytes()


def copy_images(destination: Path, files: dict[str, Path], index: dict):
    """Recheck the bytes being published in case a worker replaced an input."""
    if destination.is_symlink():
        raise ValueError("Expected a regular screenshot output directory")
    expected = {item["file"]: item["sha256"] for item in index.values()}
    for filename, source in files.items():
        data = _artifact(source.parent, filename)
        if hashlib.sha256(data).hexdigest() != expected[filename]:
            raise ValueError(f"{filename}: screenshot changed during combination")
        write_bytes(destination / filename, data)


def collect_images(suite: Suite, project: Path, home: Path, destination: Path) -> dict:
    """Only registered basenames can move from a fresh run to the public report."""
    results = {}
    if destination.is_symlink():
        raise ValueError("screenshot output must be a directory")
    previews = defaultdict(list)
    if any(img.preview for img in suite.images):
        for path in home.rglob("*.png"):
            if path.resolve().is_relative_to(home.resolve()):
                previews[path.name].append(path.parent)
    for image in suite.images:
        source = project / "reports"
        if image.preview:
            locations = previews[image.filename]
            if len(locations) != 1:
                raise ValueError(f"{suite.name}: expected one fresh {image.filename}, found {len(locations)}")
            source = locations[0]
        data = _artifact(source, image.filename)
        results[image.case] = _png_info(data, image.filename)
        write_bytes(destination / image.filename, data)
    return results


def validate_berth(record: dict, rendered: bool):
    if not isinstance(record, dict) or record.get("workload") != "berth/1":
        raise ValueError("Unexpected workload")
    if not rendered:
        if record.get("status") != "unsupported" or "frame_ms" in record:
            raise ValueError("Headless driver reported frame times")
        return
    times = record.get("frame_ms")
    if not isinstance(times, list) or not times or any(not _duration(x) or x <= 0 for x in times):
        raise ValueError("Invalid benchmark samples")
    samples = sorted(times)
    if (sum(samples) < 1999.999 or record.get("max_ms") != samples[-1]
            or not record.get("renderer") or record.get("duration_s") != 2.0):
        raise ValueError("Invalid benchmark interval")
    for rank in (50, 95, 99):
        expected = samples[(rank * len(samples) + 99) // 100 - 1]
        value = record.get(f"p{rank}_ms")
        if not _duration(value) or not math.isclose(value, expected, abs_tol=1e-6):
            raise ValueError("Invalid benchmark percentile")
    if record.get("status") != "smoke" or not record.get("adapter"):
        raise ValueError("Missing rendering evidence")


def _duration(value) -> bool:
    try:
        return type(value) in (float, int) and value >= 0 and math.isfinite(value)
    except OverflowError:
        return False


def validate_cases(rows: list, minimum: int) -> list[str]:
    issues = []
    if len(rows) < minimum:
        issues.append(f"{len(rows)} cases, expected at least {minimum}")
    ids = Counter()
    for case in rows:
        if not isinstance(case, dict) or not isinstance(case.get("id"), str) or not case["id"]:
            issues.append("invalid case ID")
            continue
        ids[case["id"]] += 1
        if case.get("ok") is not True:
            issues.append("failed id " + case["id"])
    issues.extend("duplicate id " + name for name, count in ids.items() if count > 1)
    return issues


def validate_run(registry: Registry, report: dict, phases: dict[str, int]) -> dict[str, list]:
    """Independently verify case counts, ownership and images after transport."""
    for key in ("durations_s", "phase_counts"):
        if not isinstance(report.get(key), dict) or report[key].keys() != phases.keys():
            raise ValueError(f"{key} does not match the assigned phases")
    if not isinstance(report.get("cases"), list) or not isinstance(report.get("screenshots"), dict):
        raise ValueError("Missing case or screenshot evidence")
    by_phase = {name: [] for name in phases}
    by_suite = defaultdict(set)
    for case in report["cases"]:
        if not isinstance(case, dict) or not isinstance(case.get("phase"), str) or case["phase"] not in phases:
            raise ValueError("Case from an unassigned phase")
        by_phase[case["phase"]].append(case)
    for name, rows in by_phase.items():
        count = report["phase_counts"][name]
        if type(count) is not int or count != len(rows) or not _duration(report["durations_s"][name]):
            raise ValueError(f"{name}: inconsistent case count or duration")
        issues = validate_cases(rows, phases[name])
        if issues:
            raise ValueError(f"{name}: {', '.join(issues)}")
        by_suite[registry.owner[name]].update(row["id"] for row in rows)
    images = set()
    if report["rendered"]:
        for name, present in by_suite.items():
            suite = registry.suites[name]
            missing = suite.evidence - present
            if missing:
                raise ValueError(f"{name}: missing rendered journey evidence {sorted(missing)}")
            images.update(img.case for img in suite.images)
    if report["screenshots"].keys() != images:
        raise ValueError("Screenshot index does not match the selected suites")
    if "bench" in phases:
        validate_berth(report.get("berth"), report["rendered"])
    elif "berth" in report:
        raise ValueError("Unexpected workload outside benchmark shard")
    return by_phase


def _inspect_shard(report, registry: Registry) -> Shard:
    if not isinstance(report, dict) or report.get("ok") is not True or report.get("errors") != []:
        raise ValueError("Expected a complete passing shard report")
    if report.get("registry") != registry.revision:
        raise ValueError("Manifest revision differs from this checkout")
    if (report.get("suite") != "all" or not isinstance(report.get("rendered"), bool)
            or not isinstance(report.get("engine"), str) or not report["engine"].startswith("4.7.2.stable")):
        raise ValueError("Invalid shard scope, render mode or engine")
    part = report.get("shard")
    if not isinstance(part, dict) or set(part) != {"number", "total"}:
        raise ValueError("Missing shard identity")
    return Shard(part["number"], part["total"])


def combine(paths: list[Path], registry: Registry) -> tuple[dict, dict[str, Path]]:
    """Read only local reports. No engine execution or arbitrary artifact paths."""
    seen, groups, images, files, durations = set(), {}, {}, {}, {}
    merged = {"ok": True, "errors": [], "suite": "all", "registry": registry.revision}
    partitions = None
    for path in paths:
        raw = read_json(path)
        shard = _inspect_shard(raw, registry)
        if shard.number in seen:
            raise ValueError(f"Duplicate shard {shard.number}")
        seen.add(shard.number)
        for key, value in [("shards", shard.total), ("rendered", raw["rendered"]), ("engine", raw["engine"])]:
            if merged.setdefault(key, value) != value:
                raise ValueError(f"Mismatched {key} in {path.name}")
        if partitions is None:
            partitions = registry.partition(shard.total)
        phases = partitions.get(shard.number, {})
        groups.update(validate_run(registry, raw, phases))
        durations.update(raw["durations_s"])
        if "berth" in raw:
            merged["berth"] = raw["berth"]
        if "bench" in raw:
            merged["bench"] = raw["bench"]
        if raw["rendered"]:
            source = path.with_suffix(".images")
            for name in registry.journeys(phases):
                for image in registry.suites[name].images:
                    actual = _png_info(_artifact(source, image.filename), image.filename)
                    if actual != raw["screenshots"][image.case]:
                        raise ValueError(f"{path.name}: screenshot mismatch for {image.case}")
                    images[image.case] = actual
                    files[image.filename] = source / image.filename
    if not seen or len(seen) != merged["shards"]:
        raise ValueError(f"Missing shards, received {len(seen)} of {merged.get('shards', '?')}")
    merged["cases"] = [case for key in registry.phases for case in groups[key]]
    merged["phase_counts"] = {key: len(groups[key]) for key in registry.phases}
    merged["durations_s"] = {key: durations[key] for key in registry.phases}
    merged["screenshots"] = images
    return merged, files
