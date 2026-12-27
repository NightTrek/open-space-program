"""Use synthetic desktop ZIPs only. No engine, desktop or export templates needed."""
import hashlib
import json
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import warnings
import zipfile

from desktop import APP, TARGETS
from package_inventory import compare

SCRIPT = Path(__file__).with_name("package_inventory.py").resolve()
PACK = APP + ".pck"
LICENSE = "LICENSE.txt"
NOTICES = "GODOT-NOTICES.txt"
CONTENTS = APP + ".app/Contents/"
MAC_EXE = "private bundle name"


def files(platform):
    wrapper = ("private wrapper " + platform).encode()
    common = {LICENSE: b"project notice", NOTICES: b"engine notice"}
    if platform != "macos":
        return {**common, PACK: b"game", APP + TARGETS[platform][3]: wrapper}
    return {
        **common,
        CONTENTS + "Info.plist": plistlib.dumps(dict(CFBundleExecutable=MAC_EXE)),
        CONTENTS + "MacOS/" + MAC_EXE: wrapper,
        CONTENTS + "_CodeSignature/CodeResources": b"private signature",
        CONTENTS + "Resources/" + MAC_EXE + ".pck": b"game",
        CONTENTS + "Resources/" + LICENSE: common[LICENSE],
        CONTENTS + "Resources/" + NOTICES: common[NOTICES],
        CONTENTS + "Resources/private icon.icns": b"additional wrapper data",
    }


class Inventory(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="private desktop archives ")
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.paths = {key: self.home / f"open-space-program-{target[1]}.zip"
                      for key, target in TARGETS.items()}
        for key in TARGETS:
            self.write(key, files(key))

    def write(self, platform, entries):
        method = zipfile.ZIP_STORED if platform == "windows" else zipfile.ZIP_DEFLATED
        with zipfile.ZipFile(self.paths[platform], "w", method) as archive:
            for name, content in entries.items():
                archive.writestr(APP + "/" + name, content)

    def cli(self, code):
        child = subprocess.run([sys.executable, "-B", SCRIPT, "--archives", self.home],
                               env={}, cwd=self.home, text=True, capture_output=True)
        self.assertEqual(child.returncode, code, child.stderr)
        self.assertEqual(child.stderr, "")
        self.assertNotIn("private", child.stdout)
        self.assertNotIn(str(self.home), child.stdout)
        return json.loads(child.stdout)

    def test_different_wrappers_then_missing_notice_and_equal_size_resource_edit(self):
        report = self.cli(0)
        self.assertEqual(report["status"], "match")
        self.assertEqual(report["digest_differences"], {})
        self.assertEqual(report["packages"]["macos"]["extra"], 1)
        for platform in TARGETS:
            self.assertEqual(report["packages"][platform]["sizes"][PACK], 4)
        changed = files("windows")
        del changed[NOTICES]
        changed[PACK] = b"edit"
        self.write("windows", changed)
        report = self.cli(1)
        self.assertEqual(report["status"], "different")
        self.assertEqual(report["packages"]["windows"]["missing"], [NOTICES])
        self.assertEqual(report["digest_differences"], {PACK: [["linux", "macos"], ["windows"]]})

    def test_sizes_and_inner_notices_are_compared(self):
        changed = files("macos")
        changed[CONTENTS + "Resources/" + LICENSE] = b"other"
        del changed[CONTENTS + "Resources/" + NOTICES]
        self.write("macos", changed)
        report = compare(self.home)
        self.assertEqual(report["status"], "different")
        self.assertEqual(report["packages"]["macos"]["missing"], ["bundle/" + NOTICES])
        self.assertEqual(report["packages"]["macos"]["sizes"]["bundle/" + LICENSE], 5)
        self.assertEqual(report["digest_differences"],
                         {LICENSE: [["linux", "windows", "macos"], ["macos-bundle"]]})

    def test_missing_input_is_independent_of_observed_differences(self):
        self.paths["macos"].unlink()
        report = self.cli(2)
        self.assertEqual(report["status"], "incomplete")
        self.assertEqual(report["packages"]["macos"], dict(status="missing_input"))
        self.assertEqual(report["digest_differences"], {})
        self.write("linux", {**files("linux"), PACK: b"longer data"})
        report = compare(self.home)
        self.assertEqual(report["status"], "incomplete")
        self.assertEqual(report["digest_differences"], {PACK: [["linux"], ["windows"]]})

    def test_expected_wrapper_cannot_be_substituted_by_a_basename(self):
        windows = files("windows")
        windows["private/" + APP + ".exe"] = windows.pop(APP + ".exe")
        self.write("windows", windows)
        report = compare(self.home)
        self.assertEqual(report["status"], "different")
        self.assertEqual(report["packages"]["windows"]["missing"], ["executable"])
        self.assertEqual(report["packages"]["windows"]["extra"], 1)

    def test_duplicate_and_ambiguous_names_are_never_selected_by_order(self):
        for extra in (PACK, PACK.upper()):
            with self.subTest(extra=extra), warnings.catch_warnings():
                warnings.simplefilter("ignore", UserWarning)
                self.write("linux", files("linux"))
                with zipfile.ZipFile(self.paths["linux"], "a") as archive:
                    archive.writestr(APP + "/" + extra, b"private conflicting payload")
                report = compare(self.home)
                self.assertEqual(report["packages"]["linux"], dict(status="duplicate_member"))
                self.assertEqual(report["status"], "incomplete")
                self.assertEqual(report["digest_differences"], {})

    def test_windows_trailing_dots_and_spaces_in_files_and_directories(self):
        windows = {**files("windows"), "private/notice": b"original"}
        for suffix in (".", " "):
            for name in (LICENSE + suffix, "private" + suffix + "/notice"):
                with self.subTest(name=name):
                    self.write("windows", {**windows, name: b"private conflicting payload"})
                    report = compare(self.home)
                    self.assertEqual(report["status"], "incomplete")
                    self.assertEqual(report["packages"]["windows"], dict(status="invalid_member"))
                    self.assertEqual(report["digest_differences"], {})

    def test_digest_groups_are_stable_across_member_order(self):
        copies = files("macos")
        copies[LICENSE] = b"first change"
        copies[CONTENTS + "Resources/" + LICENSE] = b"second change"
        self.write("macos", copies)
        first = compare(self.home)
        self.write("macos", dict(reversed(copies.items())))
        self.assertEqual(first, compare(self.home))

    def test_file_cannot_double_as_a_directory(self):
        self.write("linux", {**files("linux"), PACK + "/private-entry": b"private"})
        self.assertEqual(compare(self.home)["packages"]["linux"], dict(status="invalid_member"))

    def test_malformed_names_and_links_even_outside_expected_members(self):
        for name in ("../private", "private//file", "private\\file", "D:/private"):
            self.write("linux", {**files("linux"), name: b"private"})
            result = compare(self.home)
            self.assertEqual(result["packages"]["linux"], dict(status="invalid_member"))
            self.assertNotIn("private", json.dumps(result))
        self.write("linux", files("linux"))
        link = zipfile.ZipInfo(APP + "/private-link")
        link.create_system = 3
        link.external_attr = 0o120777 << 16
        with zipfile.ZipFile(self.paths["linux"], "a") as archive:
            archive.writestr(link, "../private")
        self.assertEqual(compare(self.home)["packages"]["linux"], dict(status="invalid_member"))

    def test_bad_zip_and_bad_crc_have_no_partial_results_or_private_diagnostics(self):
        self.paths["linux"].write_bytes(b"private malformed zip")
        path = self.paths["windows"]
        path.write_bytes(path.read_bytes().replace(b"game", b"edit"))
        report = self.cli(2)
        for key in ("linux", "windows"):
            self.assertEqual(report["packages"][key], dict(status="invalid_zip"))
        self.assertEqual(report["digest_differences"], {})

    def test_plist_accepts_binary_format_but_never_supplies_paths(self):
        payload = files("macos")
        info = CONTENTS + "Info.plist"
        payload[info] = plistlib.dumps(dict(CFBundleExecutable=MAC_EXE), fmt=plistlib.FMT_BINARY)
        self.write("macos", payload)
        self.assertEqual(compare(self.home)["status"], "match")
        for value in (b"<private", plistlib.dumps({}), plistlib.dumps(dict(CFBundleExecutable="../private"))):
            self.write("macos", {**payload, info: value})
            self.assertEqual(compare(self.home)["packages"]["macos"], dict(status="invalid_plist"))

    def test_malformed_plist_values_leave_other_platforms_intact(self):
        expected = compare(self.home)
        expected["status"] = "incomplete"
        expected["packages"]["macos"] = dict(status="invalid_plist")
        unknown_encoding = files("macos")[CONTENTS + "Info.plist"].replace(
            b'encoding="UTF-8"', b'encoding="x-private-unknown"')
        for value in (b"<plist><date>bad</date></plist>", b"<plist><key>private</key></plist>",
                      unknown_encoding):
            with self.subTest(value=value):
                self.write("macos", {**files("macos"), CONTENTS + "Info.plist": value})
                self.assertEqual(self.cli(2), expected)

    def test_no_extraction_execution_or_writes_and_no_public_content_hashes(self):
        def snapshot():
            return {p.name: p.read_bytes() for p in self.home.iterdir()}

        before = snapshot()
        with patch.object(zipfile.ZipFile, "extract", side_effect=AssertionError), \
                patch.object(zipfile.ZipFile, "extractall", side_effect=AssertionError), \
                patch("subprocess.Popen", side_effect=AssertionError):
            result = compare(self.home)
            self.assertEqual(result, compare(self.home))
        self.assertEqual(snapshot(), before)
        self.assertNotIn(hashlib.sha256(b"game").hexdigest(), json.dumps(result))
        self.assertNotIn("private", json.dumps(result))


if __name__ == "__main__":
    unittest.main()
