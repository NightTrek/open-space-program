"""Review tiny, synthetic full archives without starting Godot or a browser."""
import base64
from contextlib import redirect_stderr, redirect_stdout
import hashlib
from html import escape
from html.parser import HTMLParser
import io
import json
from pathlib import Path
import re
import struct
import tempfile
import unittest
from unittest.mock import patch
import warnings
from zipfile import ZipFile, ZipInfo
import zlib

from evidence import _png_info
from review_evidence import inspect_bundle
from suites import Registry


ROOT = Path(__file__).resolve().parents[1]
SENTINEL = "PRIVATE-CAPTURE-MARKER"
REVIEW = "ASSEMBLY_UI.png.review"
OTHER = "assembly_unrelated.png"


def picture(value):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    row = bytes([0, value, 21, 34, 55, 89, 144])
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">2I5B", 2, 1, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(row)) + chunk(b"IEND", b""))


def registry(root):
    # Reuse the real menu's case IDs and filenames, with tiny test images.
    declarations = root / "tests/suites"
    declarations.mkdir(parents=True)
    menu = ROOT / "tests/suites/drafting/assembly_shelf.json"
    (declarations / menu.name).write_bytes(menu.read_bytes())
    for name in ("other", "numeric"):
        entry = {"suite": name, "script": name + ".gd", "phases": [{"id": name, "checks": 1}]}
        if name == "other":
            entry["previews"] = {'extra <script>"&': OTHER}
        (declarations / (name + ".json")).write_text(json.dumps(entry), encoding="utf-8")
    return Registry.read(root / "tests", must_exist=False)


def reports(book):
    files = {"checkride.log": f"SELF-TEST PASS | {SENTINEL}\n".encode(),
             SENTINEL + ".png": picture(80), "ignored.py": b"raise AssertionError"}
    images = {}
    for suite in book.suites.values():
        for shot in suite.images:
            data = picture(len(images))
            files[shot.filename] = data
            images[shot.case] = _png_info(data, shot.filename)
    for rendered in (False, True):
        cases = []
        counts = {}
        for name, minimum in book.phases.items():
            ids = [f"case-{i}" for i in range(minimum)]
            if rendered:
                ids.extend(sorted(book.suites[book.owner[name]].evidence))
            counts[name] = len(ids)
            cases.extend({"phase": name, "id": key, "ok": True, "actual": SENTINEL} for key in ids)
        report = {"suite": "all", "registry": book.revision, "engine": "4.7.2.stable.example",
                  "rendered": rendered, "ok": True, "errors": [], "cases": cases,
                  "phase_counts": counts, "durations_s": dict.fromkeys(book.phases, 0.1),
                  "screenshots": images if rendered else {}, "private": SENTINEL}
        files["rendered.json" if rendered else "checks.json"] = json.dumps(report).encode()
    return files


class PicturePath(HTMLParser):
    """Read link labels and destinations in document order without opening a browser."""

    def __init__(self):
        super().__init__()
        self.ids = []
        self.steps = []
        self.label = None

    def handle_starttag(self, tag, pairs):
        attrs = dict(pairs)
        if "id" in attrs:
            self.ids.append(attrs["id"])
        if tag in ("a", "h2"):
            self.label = []
            self.steps.append((tag, attrs, self.label))
        elif tag in ("img", "button", "input", "select", "textarea") or "tabindex" in attrs:
            self.steps.append((tag, attrs, []))

    def handle_data(self, text):
        if self.label is not None:
            self.label.append(text)

    def handle_endtag(self, tag):
        if tag in ("a", "h2"):
            self.label = None


class FrameTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.book = registry(self.root)
        self.files = reports(self.book)
        self.source = self.root / "private flight-checks.zip"
        self.page = self.root / "private view.html"
        self.pack(self.files)

    def pack(self, files):
        with ZipFile(self.source, "w") as archive:
            for name, value in files.items():
                archive.writestr(ZipInfo(name), value)
        return "sha256:" + hashlib.sha256(self.source.read_bytes()).hexdigest()

    def cli(self, *args, suite="assembly_shelf", output=True):
        import flight_frames
        options = [str(self.source), "--suite", suite, *args]
        if output:
            options += ["--output", str(self.page)]
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = flight_frames.main(options, registry=self.book)
        self.assertEqual(err.getvalue() if code == 0 else out.getvalue(), "")
        text = out.getvalue() + err.getvalue()
        for private in (str(self.root), self.source.name, self.page.name, SENTINEL, "Traceback"):
            self.assertNotIn(private, text)
        return code, text

    def test_selected_menu_only_from_full_archive(self):
        digest = self.pack(self.files)
        self.assertEqual(inspect_bundle(self.source, self.book, archive_digest=digest).images, 5)
        before = set(self.root.iterdir())
        code, text = self.cli("--archive-digest", digest)
        self.assertEqual(code, 0, text)
        self.assertEqual(set(self.root.iterdir()) - before, {self.page})
        page = self.page.read_text(encoding="utf-8")
        pictures = re.findall('src="data:image/png;base64,([^"]+)"', page)
        menu = self.book.suites["assembly_shelf"].images
        self.assertIn(REVIEW, {shot.case for shot in menu})
        self.assertEqual([base64.b64decode(item, validate=True) for item in pictures],
                         [self.files[item.filename] for item in menu])
        for view in (text, page):
            for shot in menu:
                png = self.files[shot.filename]
                for cue in (shot.case, shot.filename, "2 × 1", f"{len(png)} bytes",
                            hashlib.sha256(png).hexdigest()):
                    self.assertIn(cue, view)
            for private in (OTHER, SENTINEL, str(self.root), self.source.name, self.page.name):
                self.assertNotIn(private, view)
            self.assertIn("Content only", view)
        self.assertNotRegex(page.lower(), r"<script|<iframe|https?://|file://|\son\w+=")
        self.assertIn("default-src 'none'", page)
        self.assertIn("img-src data:", page)

    def assert_picture_path(self, suite):
        code, text = self.cli(suite=suite)
        self.assertEqual(code, 0, text)
        path = PicturePath()
        path.feed(self.page.read_text(encoding="utf-8"))
        path.close()
        shots = self.book.suites[suite].images
        self.assertEqual(len(path.ids), len(set(path.ids)))
        self.assertEqual([tag for tag, _, _ in path.steps],
                         ["a"] * len(shots) + ["h2", "a", "img"] * len(shots))
        for i, shot in enumerate(shots):
            with self.subTest(picture=shot.filename):
                _, link, name = path.steps[i]
                start = len(shots) + 3 * i
                (_, heading, title), (_, back, label), (_, image, _) = path.steps[start:start + 3]
                self.assertEqual("".join(name), shot.filename)
                self.assertEqual("".join(title), shot.filename)
                self.assertEqual(link.get("href"), f"#frame-{i + 1}")
                self.assertEqual(heading.get("id"), link["href"][1:])
                self.assertEqual(heading.get("tabindex"), "-1")
                self.assertTrue(link.get("id"))
                self.assertEqual(back.get("href"), "#" + link["id"])
                self.assertEqual("".join(label), "Back to pictures")
                self.assertEqual(back.get("aria-label"), f"Back to pictures, {shot.filename}")
                self.assertNotIn("tabindex", link)
                self.assertNotIn("tabindex", back)
                kind = "Preview" if shot.preview else "Screenshot"
                self.assertEqual(image.get("alt"), f"{kind} for {shot.case}")

    def test_each_picture_returns_to_its_own_index_link(self):
        self.assert_picture_path("assembly_shelf")

    def test_escaped_preview_returns_to_its_index_link(self):
        self.assert_picture_path("other")

    def test_index_only_and_no_unrequested_files(self):
        before = set(self.root.iterdir())
        code, text = self.cli(output=False)
        self.assertEqual(code, 0, text)
        self.assertIn(REVIEW, text)
        self.assertNotIn(OTHER, text)
        self.assertEqual(set(self.root.iterdir()), before)

    def test_ascii_terminal_can_list_and_save_the_menu(self):
        import flight_frames
        output = io.BytesIO()
        with io.TextIOWrapper(output, encoding="ascii", write_through=True) as console, redirect_stdout(console):
            code = flight_frames.main([str(self.source), "--suite", "assembly_shelf", "--output", str(self.page)],
                                      registry=self.book)
            self.assertEqual(code, 0)
            text = output.getvalue().decode("ascii")
            self.assertIn(REVIEW, text)
            self.assertIn("2 x 1", text)
            self.assertIn("2 × 1", self.page.read_text(encoding="utf-8"))

    def test_escaped_preview_case_and_no_menu_frames(self):
        self.assertEqual(self.cli(suite="other")[0], 0)
        page = self.page.read_text(encoding="utf-8")
        self.assertIn(escape('extra <script>"&'), page)
        self.assertIn(OTHER, page)
        self.assertNotIn("<script", page.lower())
        self.assertNotIn(REVIEW, page)
        self.assertEqual(page.count("data:image/png;base64,"), 1)

    def rejected(self, *args, **options):
        code, text = self.cli(*args, **options)
        self.assertNotEqual(code, 0)
        self.assertTrue(text.strip())
        self.assertNotIn(REVIEW, text)
        self.assertFalse(self.page.exists())
        self.page.write_bytes(b"previous page")
        again, error = self.cli(*args, **options)
        self.assertEqual((again, error), (code, text))
        self.assertEqual(self.page.read_bytes(), b"previous page")
        self.page.unlink()

    def test_wrong_digest_and_unknown_or_empty_selection(self):
        self.rejected("--archive-digest", "sha256:" + "0" * 64)
        for name in ("all", "numeric", str(self.root / SENTINEL)):
            with self.subTest(suite=name):
                self.rejected(suite=name)
        self.rejected("--suite", SENTINEL)
        self.rejected("--unknown=" + SENTINEL)

    def test_full_bundle_required_including_other_suites(self):
        for name in ("checks.json", "rendered.json", "checkride.log", OTHER):
            with self.subTest(missing=name):
                self.pack({k: v for k, v in self.files.items() if k != name})
                self.rejected()
        for name in ("assembly_review.png", OTHER):
            with self.subTest(changed=name):
                self.pack({**self.files, name: picture(99)})
                self.rejected()
        self.pack({**self.files, "checkride.log": f"ERROR: {SENTINEL}".encode()})
        self.rejected()

    def test_stale_registry_invalid_fields_and_ambiguous_names(self):
        for delta in ({"registry": "0" * 64}, {"ok": False}, {"suite": SENTINEL}):
            with self.subTest(delta=delta):
                report = {**json.loads(self.files["rendered.json"]), **delta}
                self.pack({**self.files, "rendered.json": json.dumps(report).encode()})
                self.rejected()
        for name in ("ASSEMBLY_REVIEW.PNG", "../" + SENTINEL):
            with self.subTest(name=name):
                self.pack({**self.files, name: self.files["assembly_review.png"]})
                self.rejected()

    def test_index_must_identify_each_capture_exactly_once(self):
        raw = self.files["rendered.json"]
        key = (json.dumps(REVIEW) + ": ").encode()
        self.assertEqual(raw.count(key), 1)
        duplicate = raw.replace(key, key + b"null, " + key)
        report = json.loads(raw)
        shot = report["screenshots"].pop(REVIEW)
        missing = json.dumps(report).encode()
        report["screenshots"][REVIEW] = {**shot, "file": OTHER}
        remapped = json.dumps(report).encode()
        for name, data in (("duplicate", duplicate), ("missing", missing), ("remapped", remapped)):
            with self.subTest(index=name):
                self.pack({**self.files, "rendered.json": data})
                self.rejected()

    def test_duplicate_zip_member_is_rejected_even_with_identical_bytes(self):
        name = "assembly_review.png"
        with warnings.catch_warnings(), ZipFile(self.source, "a") as archive:
            warnings.simplefilter("ignore", UserWarning)
            archive.writestr(ZipInfo(name), self.files[name])
        self.rejected()

    def test_previous_output_and_archive_survive(self):
        for path in (self.page, self.source):
            with self.subTest(path=path.name):
                self.page = path
                if path != self.source:
                    path.write_bytes(b"previous")
                before = path.read_bytes()
                self.assertNotEqual(self.cli()[0], 0)
                self.assertEqual(path.read_bytes(), before)

    def test_failed_write_does_not_remove_a_new_occupant_of_the_path(self):
        def interrupted(data):
            self.page.write_bytes(b"unrelated")
            raise OSError(SENTINEL)

        with patch("flight_frames.open", create=True) as create:
            create.return_value.__enter__.return_value.write.side_effect = interrupted
            self.assertEqual(self.cli()[0], 1)
        self.assertEqual(self.page.read_bytes(), b"unrelated")

    def test_no_replacement_between_verification_and_view(self):
        import flight_frames

        def changed(*args, **kwargs):
            # Both attempts start with the same valid ZIP, even on a retry.
            self.pack(self.files)
            verified = inspect_bundle(*args, **kwargs)
            self.pack(replacement)
            return verified

        name = "assembly_review.png"
        altered = picture(99)
        for reindexed in (False, True):
            with self.subTest(reindexed=reindexed):
                replacement = {**self.files, name: altered}
                if reindexed:
                    report = json.loads(self.files["rendered.json"])
                    report["screenshots"][REVIEW] = _png_info(altered, name)
                    replacement["rendered.json"] = json.dumps(report).encode()
                with patch.object(flight_frames, "inspect_bundle", side_effect=changed):
                    self.rejected()


if __name__ == "__main__":
    unittest.main()
