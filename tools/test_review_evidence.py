"""Transport and freshness checks over small, independently assembled reports."""
from contextlib import redirect_stdout, redirect_stderr
from dataclasses import asdict, replace
import hashlib
import io
import json
from pathlib import Path
import struct
import tempfile
import unittest
from zipfile import ZIP_LZMA, ZipFile
import zlib

from evidence import _png_info
from review_evidence import Intake, inspect_bundle, main
from suites import Phase, Registry, Screenshot, Suite


EXPECTED = Intake("1" * 40, "2" * 40, "3" * 40, "flight-1")
REGISTRY = Registry([
    Suite("example", "example.gd", (Phase("unit", 1, None), Phase("bench", 1, None)),
          frozenset({"photo"}), (Screenshot("photo", "orbit.png", False),), "example.json")
], "c" * 64)


def pixel():
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">2I5B", 1, 1, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"\0\x01\x02\x03")) + chunk(b"IEND", b""))


def reports(directory):
    picture = pixel()
    (directory / "orbit.png").write_bytes(picture)
    (directory / "checkride.log").write_text("Godot\nSELF-TEST PASS | orbit\n")
    for mode in (False, True):
        raw = {
            "ok": True, "errors": [], "engine": "4.7.2.stable.official.example",
            "os": "Linux", "suite": "all", "rendered": mode, "registry": REGISTRY.revision,
            "phase_counts": {"unit": 1, "bench": 1}, "durations_s": {"unit": 0.1, "bench": 0.2},
            "cases": [{"id": "photo", "phase": "unit", "ok": True},
                      {"id": "benchmark", "phase": "bench", "ok": True}],
            "screenshots": {"photo": _png_info(picture, "orbit.png")} if mode else {},
            "bench": {"unit": "us/1000 transfers", "median": 0, "p95": 7},
            "berth": {"workload": "berth/1", "status": "unsupported"},
        }
        if mode:
            raw["berth"].update(status="smoke", renderer="gl", adapter=True, duration_s=2.0,
                                max_ms=2000, frame_ms=[2000], p50_ms=2000, p95_ms=2000, p99_ms=2000)
        (directory / ("rendered.json" if mode else "checks.json")).write_text(json.dumps(raw))


class ArchiveTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.folder = self.root / "reports"
        self.folder.mkdir()
        reports(self.folder)
        self.rendered = self.folder / "rendered.json"
        self.zip = self.root / "checks.zip"

    def compress(self, extra=None):
        with ZipFile(self.zip, "w") as archive:
            for local in self.folder.iterdir():
                archive.write(local, local.name)
            if extra:
                archive.writestr(extra, b"secret")

    def test_zip_and_directory_agree_and_neither_grants_approval(self):
        self.compress("unrelated.log")
        result = inspect_bundle(self.folder, REGISTRY)
        self.assertEqual(inspect_bundle(self.zip, REGISTRY), result)
        self.assertEqual((result.headless, result.rendered, result.images), (2, 2, 1))
        self.assertEqual(set(result.digests), {"headless", "rendered", "production-self-test"})
        self.assertNotIn("approved", asdict(result))

    def test_an_independent_download_digest_covers_the_actual_zip(self):
        self.compress()
        digest = "sha256:" + hashlib.sha256(self.zip.read_bytes()).hexdigest()
        status, result = self.call("--archive-digest", digest, source=self.zip)
        self.assertEqual((status, result["status"], result["archive_digest_checked"]),
                         (0, "content-only", True))
        self.compress("unused.log")
        self.assertEqual(self.call(source=self.zip)[0], 0)
        code, changed = self.call("--archive-digest", digest, source=self.zip)
        self.assertEqual(code, 1)
        self.assertIn("digest", changed["error"])
        self.assertFalse(changed["archive_digest_checked"])
        self.assertEqual(self.call("--archive-digest", digest)[0], 1)
        code, bad = self.call("--archive-digest", "private-value", source=self.zip)
        self.assertEqual(code, 1)
        self.assertNotIn("private-value", str(bad))

    def test_phases_bench_and_actual_files_are_required(self):
        initial = self.rendered.read_text()
        for change in (
                {"cases": []}, {"rendered": 1}, {"ok": 1}, {"errors": ["private"]},
                {"registry": "other"}, {"suite": "example"}, {"shard": None}, {"shards": 1},
                {"engine": "4.7.2.stablewrong"}, {"engine": "4.7.2.stable.other"},
                {"bench": None}, {"bench": {"unit": "us/1000 transfers", "median": 1, "p95": 0}},
                {"bench": {"unit": "us/1000 transfers", "median": True, "p95": 7}},
                {"berth": {}}, {"screenshots": {"photo": {"file": "../secret"}}}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                self.rendered.write_text(json.dumps({**json.loads(initial), **change}))
                inspect_bundle(self.folder, REGISTRY)
        for data in ('{"ok": false,' + initial[1:], '{"time":1e999,' + initial[1:], initial[:-1]):
            with self.assertRaises(ValueError):
                self.rendered.write_text(data)
                inspect_bundle(self.folder, REGISTRY)
        self.rendered.write_text(initial)
        picture = self.folder / "orbit.png"
        picture.write_bytes(pixel()[:-1])
        with self.assertRaises(ValueError):
            inspect_bundle(self.folder, REGISTRY)
        picture.unlink()
        with self.assertRaises(ValueError):
            inspect_bundle(self.folder, REGISTRY)

    def test_production_receipt_needs_exactly_one_success_and_no_errors(self):
        for log in ["", "expected SELF-TEST PASS", "SELF-TEST PASSIVE", "SELF-TEST PASS\n" * 2,
                    "SELF-TEST PASS | orbit\rSELF-TEST PASS | orbit\n",
                    "Godot Engine v4.6.stable.official.abc - fixture\nSELF-TEST PASS",
                    "SELF-TEST PASS\nSELF-TEST FAIL", "SCRIPT ERROR: bad\nSELF-TEST PASS"]:
            with self.subTest(log=log), self.assertRaises(ValueError):
                (self.folder / "checkride.log").write_text(log)
                inspect_bundle(self.folder, REGISTRY)

    def test_wrong_berth_mode_and_invalid_types_are_not_measurements(self):
        initial = self.rendered.read_text()
        for delta in [{"display": "headless"}, {"adapter": "false"}, {"renderer": True},
                      {"os": False}, {"os": " "}, {"engine": "4.6-stable (official)"}]:
            with self.subTest(delta=delta), self.assertRaises(ValueError):
                data = json.loads(initial)
                data["berth"].update(delta)
                self.rendered.write_text(json.dumps(data))
                inspect_bundle(self.folder, REGISTRY)

    def test_unsupported_workload_cannot_claim_frame_statistics(self):
        source = self.folder / "checks.json"
        initial = source.read_text()
        for key in ("frame_ms", "p50_ms", "p95_ms", "p99_ms", "max_ms"):
            with self.subTest(field=key), self.assertRaises(ValueError):
                data = json.loads(initial)
                data["berth"][key] = [1] if key == "frame_ms" else 1
                source.write_text(json.dumps(data))
                inspect_bundle(self.folder, REGISTRY)

    def test_boolean_peak_cannot_equal_a_real_one_millisecond_sample(self):
        data = json.loads(self.rendered.read_text())
        data["berth"].update(frame_ms=[1] * 2000, p50_ms=1, p95_ms=1, p99_ms=1, max_ms=1)
        self.rendered.write_text(json.dumps(data))
        inspect_bundle(self.folder, REGISTRY)
        data["berth"]["max_ms"] = True
        self.rendered.write_text(json.dumps(data))
        with self.assertRaises(ValueError):
            inspect_bundle(self.folder, REGISTRY)

    def test_lzma_corruption_is_reported_as_invalid_evidence(self):
        with ZipFile(self.zip, "w", compression=ZIP_LZMA) as archive:
            for local in self.folder.iterdir():
                archive.write(local, local.name)
            index = archive.getinfo("checks.json").header_offset
        inspect_bundle(self.zip, REGISTRY)
        data = bytearray(self.zip.read_bytes())
        filename, extra = struct.unpack_from("<HH", data, index + 26)
        data[index + 30 + filename + extra + 9] ^= 0xff
        self.zip.write_bytes(data)
        with self.assertRaises(ValueError):
            inspect_bundle(self.zip, REGISTRY)

    def test_aliases_and_links_are_not_valid_archive_files(self):
        for extra in ("../escape", "/absolute", "ORBIT.PNG", "orbit.png.", "extra ", "sub\\orbit.png"):
            with self.subTest(extra=extra), self.assertRaises(ValueError):
                self.compress(extra)
                inspect_bundle(self.zip, REGISTRY)
        self.assertFalse((self.root / "escape").exists())
        picture = self.folder / "orbit.png"
        picture.rename(self.root / "real.png")
        try:
            picture.symlink_to(self.root / "real.png")
        except OSError:
            self.skipTest("local filesystem does not support symlinks")
        with self.assertRaises(ValueError):
            inspect_bundle(self.folder, REGISTRY)

    def test_a_current_receipt_does_not_cover_substituted_results(self):
        observed = inspect_bundle(self.folder, REGISTRY)
        manifest = observed.manifest(EXPECTED)
        self.assertTrue(observed.compare(EXPECTED, manifest).complete)
        for field in ("base", "head", "tree", "attempt"):
            newer = replace(EXPECTED, **{field: "4" * 40})
            with self.subTest(field=field):
                self.assertEqual(observed.compare(newer, manifest).stale, 3)
        self.rendered.write_text(self.rendered.read_text() + "\n")
        changed = inspect_bundle(self.folder, REGISTRY)
        self.assertEqual(changed.compare(EXPECTED, manifest).failed, ("rendered",))
        self.assertFalse(changed.compare(EXPECTED, manifest).complete)

    def test_mixed_retry_and_extra_receipt_invalidate_a_bundle(self):
        observed = inspect_bundle(self.folder, REGISTRY)
        manifest = observed.manifest(EXPECTED)
        receipt = manifest["receipts"][-1]
        receipt["intake"]["attempt"] = "previous"
        decision = observed.compare(EXPECTED, manifest)
        self.assertEqual(decision.stale, 1)
        self.assertEqual(decision.missing, ("production-self-test",))
        manifest = observed.manifest(EXPECTED)
        manifest["receipts"].append(manifest["receipts"][0])
        self.assertEqual(observed.compare(EXPECTED, manifest).duplicates, ("headless",))
        invalid = observed.manifest(EXPECTED)
        invalid["receipts"][0]["sha256"] = False
        with self.assertRaises(ValueError):
            observed.compare(EXPECTED, invalid)
        for bad in (None, {}, {"receipts": []}, {"schema": "unknown", "receipts": []}):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                observed.compare(EXPECTED, bad)

    def cli(self, *args, source=None):
        console = io.StringIO()
        with redirect_stdout(console), redirect_stderr(console):
            status = main([str(source or self.folder), *args], registry=REGISTRY)
        text = console.getvalue()
        self.assertNotIn(str(self.root), text)
        return status, text

    def call(self, *args, source=None):
        status, text = self.cli("--json", *args, source=source)
        return status, json.loads(text)

    def receipt_options(self):
        receipt = self.root / "receipt.json"
        receipt.write_text(json.dumps(inspect_bundle(self.folder, REGISTRY).manifest(EXPECTED)))
        return ["--receipt", str(receipt), "--base", EXPECTED.base, "--head", EXPECTED.head,
                "--tree", EXPECTED.tree, "--attempt", EXPECTED.attempt]

    def test_plain_text_distinguishes_zip_content_receipt_and_retry(self):
        self.compress()
        digest = "sha256:" + hashlib.sha256(self.zip.read_bytes()).hexdigest()
        code, content = self.cli("--archive-digest", digest, source=self.zip)
        self.assertEqual(code, 0)
        for cue in ("digest", "content only", "unverified", "no approval"):
            self.assertIn(cue, content.lower())

        opts = self.receipt_options()
        code, matched = self.cli(*opts, source=self.zip)
        self.assertEqual(code, 0)
        self.assertRegex(matched.lower(), r"\bmatch(?:es|ed)\b.*receipt")
        self.assertIn("trust", matched.lower())
        self.assertIn("no approval", matched.lower())

        code, stale = self.cli(*opts[:-1], "retry", source=self.zip)
        self.assertEqual(code, 1)
        self.assertIn("mismatch", stale.lower())
        self.assertIn("stale", stale.lower())

    def test_plain_text_rejects_bad_arguments_and_intake_without_echoing_paths(self):
        private = str(self.root / "private-input")
        opts = self.receipt_options()
        opts[opts.index("--head") + 1] = private
        for args, expected in [(["--unknown=" + private], 2), (opts, 1)]:
            with self.subTest(expected=expected):
                code, text = self.cli(*args)
                self.assertEqual(code, expected)
                self.assertTrue(text.strip())
                self.assertNotIn("private-input", text)

    def test_plain_text_rejects_a_link_to_an_otherwise_valid_receipt(self):
        opts = self.receipt_options()
        link = self.root / "private-link"
        try:
            link.symlink_to(opts[1])
        except OSError:
            self.skipTest("local filesystem does not support symlinks")
        code, text = self.cli("--receipt", str(link), *opts[2:])
        self.assertEqual(code, 1)
        self.assertIn("receipt", text.lower())
        self.assertNotIn("private-link", text)

    def test_caller_supplies_the_expected_revision_and_trusted_receipt(self):
        code, result = self.call()
        self.assertEqual(code, 0)
        self.assertEqual(result["status"], "content-only")
        opts = self.receipt_options()
        self.assertEqual(self.call(*opts)[1]["status"], "matched")
        self.assertEqual(self.call(*opts[:-1], "later")[0], 1)
        self.assertNotEqual(self.call(*opts[:2])[0], 0)
        self.assertNotEqual(self.call("--head", EXPECTED.head)[0], 0)

    def test_ambiguous_expectations_are_usage_errors_even_if_the_last_value_matches(self):
        opts = self.receipt_options()
        for flag in opts[::2] + ["--archive-digest"]:
            with self.subTest(option=flag):
                final = opts if flag in opts else [flag, "sha256:" + "1" * 64]
                code, result = self.call(flag + "=private-override", *final)
                self.assertEqual(code, 2)
                self.assertEqual(result["status"], "invalid")
                self.assertIn(flag, result["error"])
                self.assertNotIn("private-override", str(result))

    def test_contradictory_execution_metadata_cannot_pass(self):
        original = json.loads(self.rendered.read_text())
        for field, value in (("jobs", -1), ("jobs", True), ("jobs", 1.5),
                             ("phase_timeout_s", -5), ("phase_timeout_s", True),
                             ("os", False), ("os", " "), ("berth", {**original["berth"], "display": "headless "})):
            with self.subTest(field=field, value=value):
                self.rendered.write_text(json.dumps({**original, field: value}))
                self.assertEqual(self.call()[0], 1)
        for timeout in (None, 0, 0.1, 45):
            self.rendered.write_text(json.dumps({**original, "jobs": 1, "phase_timeout_s": timeout}))
            self.assertEqual(self.call()[0], 0)

    def test_incomplete_artifacts_give_a_specific_safe_next_step(self):
        original = self.rendered.read_text()
        for delta, cue in [({"registry": "other"}, "registry"),
                           ({"shard": {}}, "unsharded"), ({"ok": False}, "failed"),
                           ({"cases": []}, "phase")]:
            with self.subTest(delta=delta):
                self.rendered.write_text(json.dumps({**json.loads(original), **delta}))
                code, result = self.call()
                self.assertEqual(code, 1)
                self.assertIn(cue, result["error"].lower())
        self.rendered.write_text(original)
        (self.folder / "orbit.png").unlink()
        self.assertIn("orbit.png", self.call()[1]["error"])
        self.rendered.unlink()
        self.assertIn("rendered.json", self.call()[1]["error"])

    def test_cli_does_not_publish_untrusted_errors_or_case_ids(self):
        raw = json.loads(self.rendered.read_text())
        raw["cases"][0].update(id="private-name", ok=False)
        self.rendered.write_text(json.dumps(raw))
        code, result = self.call()
        self.assertEqual(code, 1)
        self.assertNotIn("private-name", str(result))
        self.assertIn("rendered", str(result))


if __name__ == "__main__":
    unittest.main()
