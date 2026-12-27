"""Exercise the offline setup report with synthetic environments and local stubs."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import doctor

SCRIPT = Path(__file__).with_name("doctor.py").resolve()


class DoctorTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix="private-folder ")
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)

    def cli(self, env, *args):
        before = set(self.root.rglob("*"))
        proc = subprocess.run([sys.executable, SCRIPT, *args], env=env, cwd=self.root,
                              text=True, capture_output=True)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(proc.stderr, "")
        self.assertNotIn("private-", proc.stdout)
        self.assertNotIn(str(SCRIPT.parent), proc.stdout)
        self.assertEqual(set(self.root.rglob("*")), before)
        return proc.stdout

    def engine(self, version="4.7.2.stable.official.private-build", code=0, name="godot"):
        path = self.root / name
        path.write_text(
            "#!/bin/sh\n"
            '[ "$#" = 1 ] && [ "$1" = --version ] || exit 1\n'
            '[ -z "$UNRELATED$DISPLAY$WAYLAND_DISPLAY" ] || exit 2\n'
            '[ "$HOME" = "$PWD" ] && [ "$XDG_CACHE_HOME" = "$PWD" ] || exit 3\n'
            'echo "private-log $0" >&2\n'
            f"echo '{version}'\nexit {code}\n")
        path.chmod(0o700)
        return str(path)

    def test_empty_environment(self):
        output = self.cli({}, "--json")
        self.assertEqual(output, self.cli({}, "--json"))
        report = json.loads(output)
        self.assertEqual(report["schema"], 1)
        self.assertEqual(report["godot"], {"required": "4.7.2.stable", "status": "missing"})
        self.assertEqual(report["display"], "missing")
        self.assertEqual(report["templates"], "not_supplied")
        checks = report["checks"]
        self.assertEqual(checks["source"], {"ready": True, "command": "python3 tools/verify.py --list-suites"})
        for name in ("headless", "rendered", "desktop"):
            self.assertFalse(checks[name]["ready"])
        text = self.cli({})
        self.assertIn(checks["source"]["command"], text)
        self.assertIn("GODOT", text)
        self.assertIn("4.7.2.stable", text)

    def test_headless_with_spaces_and_no_display_or_templates(self):
        env = {"GODOT": self.engine(), "HOME": str(self.root), "UNRELATED": "private-value"}
        report = json.loads(self.cli(env, "--json"))
        self.assertEqual(report["godot"]["status"], "compatible")
        checks = report["checks"]
        self.assertEqual(checks["headless"], {"ready": True, "command": "python3 tools/verify.py"})
        self.assertFalse(checks["rendered"]["ready"])
        self.assertFalse(checks["desktop"]["ready"])
        self.assertIn("python3 tools/verify.py", self.cli(env))

    def test_path_lookup_and_display_variables(self):
        self.engine()
        for name in ("DISPLAY", "WAYLAND_DISPLAY"):
            env = {"PATH": str(self.root), name: "private-display"}
            report = json.loads(self.cli(env, "--json"))
            self.assertEqual(report["display"], "configured")
            self.assertEqual(report["checks"]["rendered"],
                             {"ready": True, "command": "python3 tools/verify.py --rendered"})
            self.assertIn("python3 tools/verify.py --rendered", self.cli(env))

    def test_explicit_engine_takes_precedence_and_errors_stay_private(self):
        env = {"PATH": str(self.root), "DISPLAY": "private-display"}
        self.engine()
        for path, status in [(str(self.root / "missing"), "missing"),
                             (self.engine("4.7.1.stable.private-build", name="other"), "mismatch"),
                             (self.engine(code=1, name="broken"), "failed")]:
            env["GODOT"] = path
            report = json.loads(self.cli(env, "--json"))
            self.assertEqual(report["godot"]["status"], status)
            self.assertFalse(report["checks"]["headless"]["ready"])
            self.assertFalse(report["checks"]["rendered"]["ready"])
            self.assertIn("GODOT", self.cli(env))

    def test_timeout_keeps_source_checks_available_and_discards_output(self):
        executable = self.engine()
        timeout = subprocess.TimeoutExpired([executable], 15, output=b"private-build")
        with patch("subprocess.check_output", side_effect=timeout) as probe:
            data = doctor.report({"GODOT": executable})
        probe.assert_called_once()
        self.assertEqual(probe.call_args.args[0], [executable, "--version"])
        self.assertEqual(probe.call_args.kwargs["timeout"], 15)
        self.assertEqual(data["godot"]["status"], "failed")
        self.assertTrue(data["checks"]["source"]["ready"])
        self.assertNotIn("private-", json.dumps(data))

    def test_missing_and_invalid_template_archives(self):
        env = {"PATH": str(self.root), "GODOT": self.engine()}
        archive = self.root / "private-templates.tpz"
        for status in ("unavailable", "mismatch"):
            if status == "mismatch":
                archive.write_text("private-contents")
            report = json.loads(self.cli(env, "--templates", archive, "--json"))
            self.assertEqual(report["templates"], status)
            self.assertFalse(report["checks"]["desktop"]["ready"])
            self.assertTrue(report["checks"]["headless"]["ready"])
            self.assertIn("tools/desktop.py", self.cli(env, "--templates", archive))

    def packaging_probe(self, banner=""):
        archive = self.root / "private-templates.tpz"
        archive.write_bytes(b"synthetic archive")
        digest = hashlib.sha256(b"synthetic archive").hexdigest()
        # A wrapper can be compatible with check.py while failing desktop.run.
        executable = self.root / "private-wrapper"
        executable.write_text(
            "#!/bin/sh\n"
            f"{banner}\n"
            'if [ "$1" = --headless ]; then\n'
            '  [ "$#" = 4 ] && [ "$2" = --path ] && [ -f "$3/project.godot" ] || exit 1\n'
            '  [ "$4" = --version ] && [ "$HOME" = "$3/home" ] || exit 2\n'
            '  [ "$XDG_DATA_HOME" = "$HOME/data" ] && [ "$XDG_CACHE_HOME" = "$HOME/cache" ] || exit 3\n'
            '  [ "$XDG_CONFIG_HOME" = "$HOME/config" ] && [ -z "$LD_LIBRARY_PATH$UNRELATED" ] || exit 4\n'
            'else\n'
            '  [ "$#" = 1 ] && [ "$1" = --version ] || exit 5\n'
            'fi\n'
            'echo 4.7.2.stable.official.private-build\n')
        executable.chmod(0o700)
        env = {"GODOT": str(executable), "PATH": str(self.root),
               "LD_LIBRARY_PATH": "private-loader", "UNRELATED": "private-value"}
        with patch.object(doctor.desktop, "TEMPLATES_SHA256", digest), patch("socket.socket") as network:
            data = doctor.report(env, archive)
        network.assert_not_called()
        self.assertEqual(data["templates"], "verified")
        self.assertTrue(data["checks"]["headless"]["ready"])
        self.assertNotIn("private-", json.dumps(data))
        return data

    def test_stderr_banner_blocks_only_packaging(self):
        data = self.packaging_probe('echo "private-status $0" >&2')
        self.assertFalse(data["checks"]["desktop"]["ready"])

    def test_packaging_uses_the_desktop_pin_and_needs_no_display(self):
        data = self.packaging_probe()
        self.assertEqual(data["checks"]["desktop"],
                         {"ready": True, "command": 'python3 tools/desktop.py "$TEMPLATES"'})
        self.assertFalse(data["checks"]["rendered"]["ready"])
        self.assertNotIn("private-", json.dumps(data))


if __name__ == "__main__":
    unittest.main()
