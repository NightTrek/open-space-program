"""Check the contents of a full Flight checks artifact against a local registry."""
from contextlib import contextmanager
from dataclasses import asdict, dataclass
import hashlib
from lzma import LZMAError
import math
from pathlib import Path, PureWindowsPath
import re
import stat
import unicodedata
from zipfile import BadZipFile, ZipFile
from zlib import error as CompressionError

from evidence import _png_info, validate_run
from suites import Registry, decode_json
from .state import MODES, Decision, Intake, Receipt, decide, valid_intake

SCHEMA = "open-orbit/review/1"
ENGINE = re.compile(r"4\.7\.2\.stable(?:\.[\w.-]+)?")


class _Problem(Exception):
    """Only trusted file names and fixed explanations may appear in diagnostics."""


def _required(read, name):
    try:
        return read(name)
    except (OSError, KeyError, ValueError, BadZipFile) as exc:
        raise _Problem(f"Check the required file {name}.") from exc


@dataclass(frozen=True)
class Bundle:
    headless: int
    rendered: int
    images: int
    phases: int
    digests: dict[str, str]

    def manifest(self, expected: Intake) -> dict:
        """For the trusted runner after successful commands on a fresh checkout."""
        if not valid_intake(expected):
            raise ValueError("Invalid run identity")
        return {"schema": SCHEMA, "receipts": [
            {"intake": asdict(expected), "mode": mode, "sha256": self.digests[mode]}
            for mode in MODES]}

    def compare(self, expected: Intake, manifest: dict) -> Decision:
        """Check already trusted receipts against newly observed bytes and identity."""
        if (not isinstance(manifest, dict) or set(manifest) != {"schema", "receipts"}
                or manifest["schema"] != SCHEMA or type(manifest["receipts"]) is not list):
            raise ValueError("Unrecognized receipt format")
        rows = []
        for record in manifest["receipts"]:
            if (not isinstance(record, dict) or set(record) != {"intake", "mode", "sha256"}
                    or not isinstance(record["intake"], dict)
                    or not isinstance(record["sha256"], str)
                    or not re.fullmatch("[0-9a-f]{64}", record["sha256"])
                    or record["mode"] not in MODES):
                raise ValueError("Invalid receipt")
            try:
                intake = Intake(**record["intake"])
            except TypeError as exc:
                raise ValueError("Invalid receipt identity") from exc
            mode = record["mode"]
            rows.append(Receipt(intake, mode, record["sha256"] == self.digests[mode]))
        return decide(expected, rows)


@contextmanager
def _reader(path: Path, archive_digest):
    """No extraction. All requested names originate in the local registry or runner."""
    if path.is_symlink():
        raise ValueError("Expected a regular reports directory or archive")
    if path.is_dir():
        if archive_digest is not None:
            raise _Problem("An archive digest needs the original ZIP file.")
        def read(name):
            item = path / name
            if item.is_symlink() or not item.is_file():
                raise ValueError("Missing or linked report")
            return item.read_bytes()
        yield read
        return
    if not path.is_file():
        raise ValueError("No reports found")
    with path.open("rb") as stream:
        if archive_digest is not None:
            if not re.fullmatch(r"sha256:[a-f0-9]{64}", archive_digest):
                raise _Problem("Expected a GitHub sha256 digest with 64 lowercase hex digits.")
            digest = hashlib.sha256()
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                digest.update(chunk)
            if "sha256:" + digest.hexdigest() != archive_digest:
                raise _Problem("The ZIP differs from the supplied archive digest.")
            stream.seek(0)
        # Reuse the opened file so replacing the path cannot redirect the parser.
        with ZipFile(stream) as archive:
            seen = set()
            for item in archive.infolist():
                name = item.filename
                key = unicodedata.normalize("NFC", name).casefold()
                if (not name or name != item.orig_filename or key in seen or "\\" in name
                        or PureWindowsPath(name).anchor or ".." in name.split("/")
                        or "/" in key or key.endswith((".", " "))
                        or stat.S_IFMT(item.external_attr >> 16) not in (0, stat.S_IFREG)):
                    raise ValueError("Ambiguous or unsafe reports archive")
                seen.add(key)
            yield archive.read


def _check_transfer(bench):
    if (not isinstance(bench, dict) or bench.get("unit") != "us/1000 transfers"
            or type(bench.get("median")) is not int or type(bench.get("p95")) is not int
            or not 0 <= bench["median"] <= bench["p95"]):
        raise ValueError("Missing transfer measurements")


def _check_report(raw: bytes, rendered: bool, registry: Registry, read):
    report = decode_json(raw.decode("utf-8"))
    if not isinstance(report, dict) or report.get("ok") is not True or report.get("errors") != []:
        raise _Problem("Run failed or has incomplete status. Inspect the local report.")
    if report.get("registry") != registry.revision:
        raise _Problem("Use the matching trusted registry or rerun the current revision.")
    if (report.get("rendered") is not rendered or report.get("suite") != "all"
            or "shard" in report or "shards" in report):
        raise _Problem("Check the mode and supply the full, unsharded results.")
    jobs = report.get("jobs", 1)
    timeout = report.get("phase_timeout_s")
    system = report.get("os", "unknown")
    if (type(jobs) is not int or jobs <= 0 or not isinstance(system, str) or not system.strip()
            or (timeout is not None and (type(timeout) not in (int, float) or timeout < 0
                                         or (type(timeout) is float and not math.isfinite(timeout))))):
        raise _Problem("Check the run platform, job count and phase timeout.")
    if (not isinstance(report.get("engine"), str)
            or not ENGINE.fullmatch(report["engine"])):
        raise _Problem("Check the Godot 4.7.2 stable build.")
    try:
        validate_run(registry, report, dict(registry.phases))
    except (ValueError, KeyError, TypeError) as exc:
        raise _Problem("Inspect phase counts, cases, image declarations and workload.") from exc
    if "bench" in registry.phases:
        berth = report["berth"]
        if "os" in berth and (type(berth["os"]) is not str or not berth["os"].strip()):
            raise ValueError("Invalid workload platform")
        # validate_run checks the samples and their order statistics. Equality
        # with the largest sample alone cannot distinguish True from 1 ms.
        if rendered and type(berth["max_ms"]) not in (int, float):
            raise ValueError("Invalid workload maximum")
        if not rendered and {"p50_ms", "p95_ms", "p99_ms", "max_ms"} & berth.keys():
            raise ValueError("Headless workload cannot report timing statistics")
        display = berth.get("display")
        if "display" in berth and (type(display) is not str or not display.strip()
                                    or (display.strip().lower() == "headless") == rendered):
            raise ValueError("Contradictory display mode")
        if "engine" in berth and (type(berth["engine"]) is not str or not re.fullmatch(
                r"4\.7\.2[-.]stable(?:[. ].*)?", berth["engine"])):
            raise ValueError("Contradictory workload engine")
        if rendered and (berth["adapter"] is not True or type(berth["renderer"]) is not str
                         or not berth["renderer"].strip()):
            raise ValueError("Missing rendering details")
    if "unit" in registry.phases:
        _check_transfer(report.get("bench"))
    if rendered:
        for suite in registry.suites.values():
            for image in suite.images:
                # The report digest covers these verified image hashes transitively.
                try:
                    info = _png_info(_required(read, image.filename), image.filename)
                except ValueError as exc:
                    raise _Problem(f"Check PNG framing and integrity for {image.filename}.") from exc
                saved = report["screenshots"][image.case]
                if (info != saved or any(type(saved[key]) is not type(value)
                                         for key, value in info.items())):
                    raise _Problem(f"Screenshot differs from index for {image.filename}.")
    return report["engine"], len(report["cases"]), len(report["screenshots"])


def checkride(raw: bytes, engine: str | None = None):
    lines = raw.decode("utf-8").replace("\r\n", "\n").replace("\r", "\n").split("\n")
    for line in lines:
        if line.startswith("Godot Engine v"):
            version = line.split(" - ", 1)[0].removeprefix("Godot Engine v")
            if not ENGINE.fullmatch(version) or (engine is not None and version != engine):
                raise ValueError("Contradictory self-test engine")
            engine = version
    passes = [row for row in lines if re.fullmatch(r"SELF-TEST PASS(?: \| .*)?", row)]
    if len(passes) != 1 or b"ERROR:" in raw or b"SELF-TEST FAIL" in raw:
        raise ValueError("Production self-test needs one success and no errors")


def inspect_bundle(source: Path, registry: Registry, *, archive_digest=None) -> Bundle:
    stage = "archive"
    try:
        with _reader(source, archive_digest) as read:
            stage = "headless"
            headless = _required(read, "checks.json")
            engine, count, _ = _check_report(headless, False, registry, read)
            stage = "rendered"
            rendered = _required(read, "rendered.json")
            build, drawn, images = _check_report(rendered, True, registry, read)
            if build != engine:
                raise ValueError("Mismatched engines")
            stage = "production-self-test"
            log = _required(read, "checkride.log")
            checkride(log, engine)
            digests = {mode: hashlib.sha256(raw).hexdigest()
                       for mode, raw in zip(MODES, (headless, rendered, log), strict=True)}
            return Bundle(count, drawn, images, len(registry.phases), digests)
    except _Problem as exc:
        raise ValueError(f"Invalid {stage} evidence. {exc}") from exc
    except (OSError, KeyError, TypeError, ValueError, OverflowError, RuntimeError,
            BadZipFile, CompressionError, LZMAError, EOFError) as exc:
        # Keep names, paths, log text and parser errors from incoming files private.
        raise ValueError(f"Missing or invalid {stage} evidence") from exc
