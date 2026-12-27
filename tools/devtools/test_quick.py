"""Offline smoke tests. Real-checkout discovery only lists scripts."""
from contextlib import redirect_stderr, redirect_stdout
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from devtools import quick


class QuickTests(unittest.TestCase):
    def setUp(self):
        tree = tempfile.TemporaryDirectory()
        self.addCleanup(tree.cleanup)
        self.root = Path(tree.name) / "checkout"
        self.put("tools/tasks.py", "print('private log')")
        self.put("tools/contexts.py", "import sys\nassert sys.argv[1:] == ['audit']")
        self.put("tools/test_one.py", "import sys\nsys.exit(3)")
        self.put("verification/nested/test_two.py",
                 "from pathlib import Path\nPath('ran').write_text('done')")

    def put(self, path, text):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")

    def invoke(self, *args, expected=0):
        with patch.object(quick, "ROOT", self.root), redirect_stdout(io.StringIO()) as out:
            self.assertEqual(quick.main(list(args)), expected)
        self.assertNotIn(str(self.root), out.getvalue())
        self.assertNotIn("private", out.getvalue())
        return out.getvalue()

    def test_listing_never_loads_scripts_and_excludes_other_roots(self):
        self.put("verification/extra.py", "raise RuntimeError")
        self.put("client/test_other.py", "raise RuntimeError")
        self.put("tools/__pycache__/test_cache.py", "raise RuntimeError")
        with patch.object(quick.subprocess, "run") as run:
            report = json.loads(self.invoke("--list", "--json"))
            run.assert_not_called()
        self.assertEqual((report["mode"], report["count"], report["failed"]), ("list", 4, None))
        self.assertEqual([row["command"] for row in report["checks"]], [
            "python3 -B tools/tasks.py", "python3 -B tools/contexts.py audit",
            "python3 -B tools/test_one.py", "python3 -B verification/nested/test_two.py"])
        self.assertFalse((self.root / "ran").exists())
        self.assertIn("No checks run", self.invoke("--list"))

    def test_exit_codes_continue_and_logs_stay_local(self):
        self.put("tools/test_second.py", "raise ValueError('private failure')")
        report = json.loads(self.invoke("--json", expected=1))
        self.assertEqual((report["mode"], report["count"], report["failed"]), ("run", 5, 2))
        self.assertEqual([row["exit_code"] for row in report["checks"]], [0, 0, 3, 1, 0])
        self.assertTrue((self.root / "ran").exists())
        text = self.invoke(expected=1)
        for script in ("one", "second"):
            self.assertIn(f"python3 -B tools/test_{script}.py", text)

    def test_a_zero_exit_can_hide_unrun_or_skipped_tests(self):
        self.put("tools/test_one.py", "import unittest\nunittest.TextTestRunner().run(unittest.TestSuite())")
        self.put("tools/test_skipped.py",
                 "import unittest\nclass Case(unittest.TestCase):\n"
                 "    @unittest.skip('private cause')\n    def test_skip(self): pass\n"
                 "    def test_ok(self): pass\nunittest.main()")
        result = json.loads(self.invoke("--json"))
        zero, skipped, plain = result["checks"][2:]
        self.assertEqual((zero["tests"], zero["skipped"]), (0, 0))
        self.assertEqual((skipped["tests"], skipped["skipped"]), (2, 1))
        self.assertIsNone(plain["tests"])
        text = self.invoke()
        self.assertIn("1 skipped", text)
        self.assertIn("0 tests", text)
        self.assertIn("no unittest count", text)

    def test_links_and_non_files_are_excluded(self):
        outside = self.root.parent / "elsewhere"
        outside.mkdir()
        (outside / "test_other.py").write_text("raise RuntimeError")
        (self.root / "tools/test_directory.py").mkdir()
        try:
            (self.root / "tools/test_link.py").symlink_to(outside / "test_other.py")
            (self.root / "verification/link").symlink_to(outside, target_is_directory=True)
        except OSError:
            self.skipTest("Symbolic links unavailable")
        self.assertEqual(json.loads(self.invoke("--list", "--json"))["count"], 4)

    def test_failure_to_launch_and_bad_options_are_local(self):
        with patch.object(quick.subprocess, "run", side_effect=OSError("private error")) as run:
            report = json.loads(self.invoke("--json", expected=1))
            self.assertEqual((report["failed"], run.call_count), (4, 4))
            run.reset_mock()
            with redirect_stderr(io.StringIO()):
                self.invoke("../outside.py", expected=2)
            run.assert_not_called()

    def test_parse_errors_do_not_echo_input_paths(self):
        with redirect_stderr(io.StringIO()) as err:
            self.invoke("--json", "--unexpected=/private/example", expected=2)
        self.assertNotIn("private", err.getvalue())
        self.assertIn("--help", err.getvalue())

    def test_real_discovery_includes_both_check_modules_and_this_script(self):
        with redirect_stdout(io.StringIO()) as out:
            self.assertEqual(quick.main(["--list", "--json"]), 0)
        commands = [row["command"] for row in json.loads(out.getvalue())["checks"]]
        for path in ("tools/test_check.py", "verification/coast/test_check.py", "tools/devtools/test_quick.py"):
            self.assertIn("python3 -B " + path, commands)


if __name__ == "__main__":
    unittest.main()
