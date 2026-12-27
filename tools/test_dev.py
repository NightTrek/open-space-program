"""Exercise contributor entry points without a game binary or a network."""
import contextlib
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from devtools import full, production
from devtools.fixtures import isolated_environment
from review_evidence import Intake, inspect_bundle
from test_review_evidence import REGISTRY, reports

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "tools/dev.py"


class Entrypoints(unittest.TestCase):
    def run_cli(self, *args):
        return subprocess.run([sys.executable, "-B", SCRIPT, *args], cwd=ROOT, text=True,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT)

    def test_help_names_distinct_review_layers(self):
        help_text = self.run_cli()
        self.assertEqual(help_text.returncode, 0)
        for word in ("quick", "review", "proof", "full", "evidence", "packet", "exercise", "focus", "self-test"):
            self.assertIn(word, help_text.stdout)
        self.assertEqual(self.run_cli("quickly").returncode, 2)

    def test_production_command_fails_safely_without_an_editor(self):
        with patch.dict("os.environ", GODOT="no-such-executable"):
            result = self.run_cli("self-test")
            self.assertEqual(result.returncode, 1)
            self.assertIn("GODOT", result.stdout)
            self.assertNotIn("Traceback", result.stdout)
            self.assertNotIn("no-such-executable", result.stdout)

    def test_planning_and_read_only_commands_work_with_no_game(self):
        with patch.dict("os.environ", GODOT="no-such-executable"):
            listing = self.run_cli("quick", "--list", "--json")
            self.assertEqual(json.loads(listing.stdout)["mode"], "list")
            plan = self.run_cli("review", "--path", "tests/sandbox_day.gd", "--json")
            self.assertFalse(json.loads(plan.stdout)["checks_run"])
            proof = self.run_cli("proof", "--list")
            self.assertEqual(proof.returncode, 0)
            self.assertIn("claims", proof.stdout)
            selected = self.run_cli("focus", "sandbox_day", "--list-suites")
            self.assertEqual(selected.returncode, 0)
            self.assertEqual(list(json.loads(selected.stdout)["suites"]), ["sandbox_day"])
            for override in ("--suite=bench", "--sui=bench"):
                self.assertEqual(self.run_cli("focus", "sandbox_day", override, "--list-suites").returncode, 2)
            result = self.run_cli("full", "--plan", "--jobs", "2")
            self.assertEqual(result.returncode, 0)
            self.assertIn("--rendered", result.stdout)
            self.assertIn("--self-test", result.stdout)
            self.assertIn("--jobs 2", result.stdout)
            self.assertIn("No checks run", result.stdout)
            self.assertNotEqual(self.run_cli("full", "--jobs", "0").returncode, 0)


    @unittest.skipUnless(shutil.which("git"), "fixture check needs Git")
    def test_fixture_git_writes_stay_in_the_disposable_project(self):
        # Simulate the alternate index exported by a parent Git process.
        with tempfile.TemporaryDirectory() as work:
            index = Path(work) / "external-index"
            with patch.dict(os.environ, GIT_INDEX_FILE=str(index)):
                fixture = FullRun("test_new_attempts_have_separate_evidence_even_on_an_unchanged_tree")
                try:
                    fixture.setUp()
                    self.assertFalse(index.exists())
                    self.assertEqual(fixture.run_full()[0], 0)
                finally:
                    fixture.doCleanups()
                self.assertEqual(os.environ["GIT_INDEX_FILE"], str(index))


class ProductionTests(unittest.TestCase):
    def invoke(self, *args):
        console = io.StringIO()
        with contextlib.redirect_stderr(console), contextlib.redirect_stdout(console):
            code = production.main(list(args))
        self.assertNotIn("private-input", console.getvalue())
        self.assertNotIn("Traceback", console.getvalue())
        return code

    def test_isolation_and_cleanup_even_when_the_child_fails(self):
        homes = []
        settings = ("HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME",
                    "APPDATA", "USERPROFILE", "LOCALAPPDATA", "TMP", "TEMP", "TMPDIR")

        def engine(command, *, cwd, check, stdout, stderr, env):
            self.assertEqual(command, ["local-editor", "--headless", "--", "--self-test"])
            self.assertEqual(cwd, ROOT)
            self.assertTrue(check)
            self.assertEqual(stderr, subprocess.STDOUT)
            self.assertNotIn("PRIVATE_SETTING", env)
            self.assertEqual({env[key] for key in settings}, {env["HOME"]})
            home = Path(env["HOME"])
            self.assertNotIn("private-input", str(home))
            self.assertTrue(home.is_dir())
            homes.append(home)
            (home / "cache").write_bytes(b"private-input")
            stdout.write(b"SELF-TEST PASS\n")
            if len(homes) == 2:
                raise subprocess.CalledProcessError(1, ["private-input"])

        names = {key: "private-input" for key in (*settings, "PRIVATE_SETTING")}
        with patch.dict("os.environ", names, GODOT="local-editor"), patch.object(subprocess, "run", engine):
            self.assertEqual(self.invoke(), 0)
            self.assertEqual(self.invoke(), 1)
        self.assertEqual(len(homes), 2)
        self.assertTrue(all(not home.exists() for home in homes))

    def test_misleading_success_stays_in_a_private_log_and_is_never_reused(self):
        raw = b"SCRIPT ERROR: private-input\nSELF-TEST PASS\n"
        with tempfile.TemporaryDirectory() as work, patch.object(subprocess, "run") as run:
            log = Path(work) / "private-input.log"
            run.side_effect = lambda *a, **opts: opts["stdout"].write(raw)
            self.assertEqual(self.invoke("--log", str(log)), 1)
            self.assertEqual(log.read_bytes(), raw)
            self.assertEqual(self.invoke("--log", str(log)), 1)
            self.assertEqual(self.invoke("--log", str(log), "--log=private-input"), 2)
            self.assertEqual(log.read_bytes(), raw)
            run.assert_called_once()


@unittest.skipUnless(shutil.which("git"), "snapshot checks use local Git")
class FullRun(unittest.TestCase):
    """Use a tiny real Git graph. Replace only the expensive engine commands."""

    def git(self, *args):
        return subprocess.check_output(["git", "-c", "user.name=Review", "-c",
            "user.email=review@example.invalid", *args], text=True, cwd=self.project, stderr=subprocess.PIPE).strip()

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        env = patch.dict(os.environ, isolated_environment(), clear=True)
        env.start()
        self.addCleanup(env.stop)
        self.base = Path(temp.name)
        self.project = self.base / "project"
        self.project.mkdir()
        self.git("init", "--quiet")
        self.git("config", "commit.gpgsign", "false")
        (self.project / "start").write_bytes(b"original")
        (self.project / ".gitignore").write_text("private\n")
        self.git("add", ".")
        self.git("commit", "-qm", "base")
        self.initial = self.git("rev-parse", "HEAD")
        (self.project / "start").write_bytes(b"current")
        self.git("commit", "-qam", "revision")
        (self.project / "private").write_bytes(b"local only")
        self.head = self.git("rev-parse", "HEAD")
        self.tree = self.git("rev-parse", "HEAD^{tree}")
        self.destination = self.base / "run"

    def run_full(self, *args, fail="", log=b"SELF-TEST PASS | orbit\n"):
        executed = []

        def engine(project, command, profile):
            self.assertNotEqual(project, self.project)
            self.assertFalse((project / "private").exists())
            self.assertEqual((project / "start").read_bytes(), b"current")
            self.assertTrue((self.destination / "intake.json").exists())
            mode = "self-test" if "--self-test" in command else (
                "rendered" if "--rendered" in command else "headless")
            executed.append(mode)
            if mode == fail:
                raise subprocess.CalledProcessError(1, ["private"])
            if mode == "rendered":
                folder = project / "reports"
                folder.mkdir(exist_ok=True)
                reports(folder)
            if mode == "self-test":
                (project / "reports/checkride.log").write_bytes(log)

        with patch.object(full, "ROOT", self.project), patch.object(full, "execute", engine), \
                patch.object(full.Registry, "read", return_value=REGISTRY), \
                contextlib.redirect_stderr(io.StringIO()) as err, contextlib.redirect_stdout(io.StringIO()):
            code = full.main(["--out", str(self.destination), "--base", self.initial, *args])
        self.assertNotIn(str(self.project), err.getvalue())
        return code, executed

    def test_new_attempts_have_separate_evidence_even_on_an_unchanged_tree(self):
        for number in (1, 2):
            self.destination = self.base / str(number)
            code, modes = self.run_full()
            self.assertEqual(code, 0)
            self.assertEqual(modes, ["headless", "rendered", "self-test"])
            intake = Intake(**json.loads((self.destination / "intake.json").read_text()))
            self.assertEqual((intake.base, intake.head, intake.tree), (self.initial, self.head, self.tree))
            manifest = json.loads((self.destination / "receipt.json").read_text())
            report = inspect_bundle(self.destination / "reports", REGISTRY)
            self.assertTrue(report.compare(intake, manifest).complete)
            if number == 1:
                previous = intake
            else:
                self.assertEqual(report.compare(previous, manifest).stale, 3)

    def test_preserve_failure_without_publishing_a_success_receipt(self):
        for mode in ("headless", "rendered", "self-test", "bad-log"):
            with self.subTest(mode=mode):
                self.destination = self.base / mode
                code, _ = self.run_full(fail=mode, log=b"SELF-TEST FAIL")
                self.assertEqual(code, 1)
                self.assertFalse((self.destination / "receipt.json").exists())
                self.assertTrue((self.destination / "intake.json").exists())

    def assert_snapshot_rejected(self):
        self.assertEqual(self.run_full(), (1, []))
        self.assertEqual([p.name for p in self.destination.iterdir()], ["intake.json"])
        intake = json.loads((self.destination / "intake.json").read_text())
        self.assertEqual(intake["tree"], self.git("rev-parse", "HEAD^{tree}"))
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_export_substitution_cannot_change_the_tested_blob(self):
        (self.project / ".gitattributes").write_bytes(b"stamp export-subst\n")
        (self.project / "stamp").write_bytes(b"$Format:%H$")
        self.git("add", ".gitattributes", "stamp")
        self.git("commit", "-qm", "expand stamp on export")
        self.assert_snapshot_rejected()

    def test_tracked_reports_cannot_supply_a_new_attempt(self):
        folder = self.project / "reports"
        folder.mkdir()
        reports(folder)
        self.git("add", "-f", "reports")
        self.git("commit", "-qm", "old successful reports")
        self.assert_snapshot_rejected()

    def test_linked_worktree_with_sha256_objects(self):
        self.project = self.base / "sha256"
        self.project.mkdir()
        try:
            self.git("init", "--quiet", "--object-format=sha256")
        except subprocess.CalledProcessError:
            self.skipTest("Git lacks SHA-256 repository support")
        (self.project / "start").write_bytes(b"current")
        self.git("add", "start")
        self.git("-c", "commit.gpgsign=false", "commit", "-qm", "linked snapshot")
        self.initial = self.git("rev-parse", "HEAD")
        self.assertEqual(len(self.initial), 64)
        linked = self.base / "linked worktree"
        self.git("worktree", "add", "--quiet", "--detach", str(linked), self.initial)
        self.project = linked
        self.assertEqual(self.run_full(), (0, ["headless", "rendered", "self-test"]))
        intake = json.loads((self.destination / "intake.json").read_text())
        self.assertEqual(intake["head"], self.initial)
        self.assertEqual(intake["tree"], self.git("rev-parse", "HEAD^{tree}"))

    def test_unrelated_or_dirty_input_never_gets_a_current_label(self):
        foreign = self.git("commit-tree", self.tree, "-m", "unrelated")
        for supplied in (foreign, "missing", "--help", ""):
            self.assertEqual(self.run_full("--head=" + supplied), (1, []))
        (self.project / "start").write_bytes(b"dirty")
        self.assertEqual(self.run_full(), (1, []))
        self.assertFalse(self.destination.exists())

    def test_implicit_output_cannot_follow_a_link_to_another_checkout(self):
        alternate = self.base / "alternate"
        alternate.mkdir()
        (self.project / ".git/info").mkdir(exist_ok=True)
        (self.project / ".git/info/exclude").write_text("reports\n")
        try:
            (self.project / "reports").symlink_to(alternate, target_is_directory=True)
        except OSError:
            self.skipTest("Symbolic links unavailable")
        self.assertEqual(self.git("status", "--porcelain"), "")
        with patch.object(full, "ROOT", self.project), \
                patch.object(full, "snapshot", side_effect=ValueError) as snapshot, \
                contextlib.redirect_stderr(io.StringIO()), contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(full.main([]), 1)
        self.assertEqual(list(alternate.iterdir()), [])
        snapshot.assert_not_called()
        self.assertEqual(self.run_full()[0], 0)  # Explicit fresh output remains usable.

    def test_ambiguous_intake_never_runs_or_creates_output(self):
        for args in (("--head", "missing", "--head=HEAD"), ("--base=HEAD",),
                     ("--out", str(self.project / "other"))):
            with self.subTest(option=args[0]):
                self.assertEqual(self.run_full(*args), (2, []))
                self.assertFalse(self.destination.exists())

    def test_clean_native_crlf_worktree_can_run_the_checks(self):
        self.git("config", "core.autocrlf", "true")
        path = self.project / "line.txt"
        path.write_bytes(b"flight\n")
        self.git("add", path.name)
        self.git("commit", "-qm", "regular text")
        path.unlink()
        self.git("checkout", "HEAD", "--", path.name)
        self.assertEqual(path.read_bytes(), b"flight\r\n")
        # A timestamp change makes Git recheck the line endings on disk.
        path.touch()
        self.assertEqual(self.git("--no-optional-locks", "status", "--porcelain"), "")
        self.assertEqual(self.run_full(), (0, ["headless", "rendered", "self-test"]))

    def test_git_archive_uses_exact_blobs_under_crlf_settings(self):
        self.git("config", "core.autocrlf", "true")
        (self.project / "text").write_bytes(b"flight\n")
        self.git("add", "text")
        self.git("commit", "-qm", "regular text")
        with patch.object(full, "ROOT", self.project):
            extracted = full.snapshot(self.git("rev-parse", "HEAD"), self.base)
        self.assertEqual((extracted / "text").read_bytes(), b"flight\n")

    def test_cannot_use_git_from_an_enclosing_directory(self):
        sub = self.project / "private"
        sub.unlink()
        sub.mkdir()
        with patch.object(full, "ROOT", sub), self.assertRaises((ValueError, subprocess.CalledProcessError)):
            full.resolve("HEAD")

    def test_temporary_directory_alias_can_be_resolved(self):
        alias = self.base / "alias"
        try:
            alias.symlink_to(self.base, target_is_directory=True)
        except OSError:
            self.skipTest("directory symlink unavailable")
        with patch.object(full, "ROOT", self.project):
            extracted = full.snapshot(self.head, alias)
        self.assertEqual((extracted / "start").read_bytes(), b"current")

    def test_never_reuse_an_old_output_folder(self):
        self.destination.mkdir()
        marker = self.destination / "prior"
        marker.write_bytes(b"private")
        self.assertEqual(self.run_full(), (1, []))
        self.assertEqual(marker.read_bytes(), b"private")


if __name__ == "__main__":
    unittest.main()
