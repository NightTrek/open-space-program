"""Offline examples for a review plan. Nothing in the subject tree should run."""
from contextlib import redirect_stderr, redirect_stdout
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import review
from devtools.fixtures import isolated_environment
from review.planning import supporting_checks

ENGINE = "core/rigid/propulsion.gd"
SCREEN = "client/sandbox/main.gd"
MANIFEST = "tests/suites/flight/tanks.json"
SCRIPT = "tests/flight/tanks.gd"


class ReviewCase(unittest.TestCase):
    def call(self, *args, error=False):
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = review.main(list(args))
        if error:
            self.assertNotEqual(code, 0)
            self.assertEqual(out.getvalue(), "")
            self.assertTrue(err.getvalue())
            self.assertNotIn("Traceback", err.getvalue())
            return err.getvalue()
        self.assertEqual(code, 0, err.getvalue())
        self.assertEqual(err.getvalue(), "")
        return out.getvalue()

    def plan(self, *args):
        return json.loads(self.call(*args, "--json"))


class PlanTests(ReviewCase):
    def test_real_clock_replay_links_to_requirement_and_registered_script(self):
        plan = self.plan("--task", "M50-01", "--path", "tests/rigid/clock_partitions.gd")
        task = plan["tasks"]["M50-01"]
        self.assertEqual(task["goal"], "SIM-01")
        self.assertRegex(task["requirement"], r"^docs/03-flight.md#L[0-9]+$")
        self.assertIn("clock_partitions", plan["focus"])
        self.assertEqual(plan["focus"]["clock_partitions"]["script"], "tests/rigid/clock_partitions.gd")
        self.assertFalse(plan["checks_run"])
        self.assertIn("python3 tools/check.py --suite clock_partitions", plan["commands"]["focused"])
        self.assertNotIn(str(review.ROOT), json.dumps(plan))

    def test_godot_uid_uses_its_script_scope_without_hiding_the_changed_file(self):
        uid = "tests/rigid/clock_partitions.gd.uid"
        other = uid + ".bak"
        result = self.plan("--task", "M50-01", "--path", uid, other)
        self.assertEqual(result["outside_task"], [other])
        self.assertEqual(result["tasks"]["M50-01"]["paths"], [uid])
        self.assertEqual(result["paths"], [uid, other])
        self.assertIn("clock_partitions", result["focus"])
        engine = self.plan("--path", ENGINE + ".uid")
        self.assertIn("dynamics", engine["impact"]["direct"])
        self.assertTrue(any("propellant" in cmd for cmd in engine["commands"]["formal"]))

    def test_distinct_paths_mixed_areas_and_outside_task(self):
        args = ["--task", "M50-01", "--path", ENGINE, "tools/work/claims.py",
                "--path", "./" + ENGINE, "tests/rigid/clock_partitions.gd", "new area/file.txt"]
        plan = self.plan(*args)
        self.assertEqual(plan, self.plan(*args))
        self.assertEqual(plan["paths"].count(ENGINE), 1)
        self.assertEqual(sorted(plan["outside_task"]), sorted([ENGINE, "tools/work/claims.py", "new area/file.txt"]))
        self.assertIn("dynamics", plan["impact"]["direct"])
        self.assertIn("sandbox", plan["impact"]["downstream"])
        self.assertIn("new area/file.txt", plan["impact"]["unassigned"])
        self.assertIn(ENGINE, plan["contracts"])
        self.assertIn("solver_performance", plan["focus"])
        for name in ("claims", "propellant"):
            self.assertIn(f"python3 -B verification/{name}/check.py", plan["commands"]["formal"])
        self.assertIn("python3 tools/dev.py proof --all --prove", plan["commands"]["formal"])
        self.assertTrue(plan["gaps"])
        self.assertEqual(plan["commands"]["integration"], [
            "python3 tools/verify.py --phase-timeout 0",
            "xvfb-run -a env LIBGL_ALWAYS_SOFTWARE=1 python3 tools/verify.py --rendered --phase-timeout 0",
            "python3 tools/dev.py self-test",
        ])

    def test_shared_palette_recalls_the_rendered_docking_collar_regression(self):
        args = ("--path", "client/program/palette.gd")
        report = self.plan(*args)
        command = "python3 tools/check.py --rendered --suite berthing_ui"
        self.assertIn(command, report["commands"]["focused"])
        reason = report["focus"]["berthing_ui"]["reason"]
        self.assertIn("BERTH_UI.band.ports.1", reason)
        self.assertIn("PR #95", reason)
        self.assertIn("88c53cc", reason)
        self.assertIn("BERTH_UI.band.ports.1", self.call(*args))

    def test_chart_recalls_the_rendered_burn_globe_comparison(self):
        chart = "client/projection/chart.gd"
        command = "python3 tools/check.py --rendered --suite burn_surface"
        for paths in ((chart,), (chart + ".uid",), (chart, chart + ".uid")):
            with self.subTest(paths=paths):
                report = self.plan("--path", *paths)
                focused = report["commands"]["focused"]
                self.assertEqual(focused.count(command), 1)
                self.assertIn("projection_ui", report["focus"])
                reason = report["focus"]["burn_surface"]["reason"]
                self.assertIn("PROJUI.burn_surface.globe.orbit", reason)
                self.assertIn("PR #298", reason)
        self.assertNotIn(command, self.plan("--path", "client/program/palette.gd")["commands"]["focused"])

    def test_contributor_tools_and_receipts_have_specific_checks(self):
        for path in ("tools/dev.py", "tools/devtools/quick.py"):
            focused = self.plan("--path", path)["commands"]["focused"]
            self.assertIn("python3 -B tools/test_dev.py", focused)
            self.assertIn("python3 tools/dev.py quick", focused)
        for path in ("tools/review_evidence/state.py", "verification/review/intake.smt2"):
            commands = self.plan("--path", path)["commands"]
            self.assertIn("python3 -B tools/test_review_evidence.py", commands["focused"])
            self.assertIn("python3 -B verification/review/test_review.py", commands["focused"])
            self.assertIn("python3 tools/dev.py proof --only review", commands["formal"])
            self.assertIn("python3 tools/dev.py proof --all --prove", commands["formal"])

    def test_onboarding_and_contributor_prompts_point_to_guide_checks(self):
        for path in ("AGENTS.md", "CONTRIBUTING.md", "docs/developer-experience.md", "docs/review/plan.md",
                     ".agents/skills/orbit-proof/SKILL.md", ".agents/skills/orbit-proof/agents/openai.yaml",
                     ".codex/agents/orbit_reviewer.toml", ".github/pull_request_template.md"):
            with self.subTest(path=path):
                focused, formal = supporting_checks([path])
                self.assertIn("python3 -B tools/devtools/test_guide.py", focused)
                self.assertFalse(formal)

    def test_diagnostics_and_their_tests_have_specific_reruns(self):
        for name in ("doctor", "first_failure", "journey_card"):
            for path in (f"tools/{name}.py", f"tools/test_{name}.py"):
                with self.subTest(path=path):
                    focused, _ = supporting_checks([path])
                    self.assertEqual(focused.count(f"python3 -B tools/test_{name}.py"), 1)
                    self.assertNotIn("python3 tools/dev.py quick", focused)
                    self.assertFalse(any("tools/check.py --suite" in cmd for cmd in focused))

    def test_frame_viewer_pairs_the_reader_and_picture_checks(self):
        paths = ["tools/flight_frames.py", "tools/test_flight_frames.py", "docs/review/flight-frames.md"]
        reader = "python3 -B tools/test_review_evidence.py"
        viewer = "python3 -B tools/test_flight_frames.py"
        for path in paths:
            with self.subTest(path=path):
                focused, _ = supporting_checks([path])
                self.assertEqual(focused.count(reader), 1)
                self.assertEqual(focused.count(viewer), 1)
        report = self.plan("--path", *paths, "tools/review_evidence/bundle.py")
        self.assertFalse(report["checks_run"])
        self.assertEqual(report["commands"]["focused"].count(reader), 1)
        self.assertEqual(report["commands"]["focused"].count(viewer), 1)
        self.assertIn("python3 tools/dev.py proof --only review", report["commands"]["formal"])

    def test_frame_viewer_tracks_its_inputs_without_selecting_lookalikes(self):
        viewer = "python3 -B tools/test_flight_frames.py"
        for path in ("tools/evidence.py", "tools/suites.py", "tools/devtools/options.py",
                     "tools/review_evidence/__init__.py", "tools/review_evidence/bundle.py", "tools/review_evidence/state.py",
                     "tests/suites/drafting/assembly_shelf.json"):
            with self.subTest(path=path):
                self.assertIn(viewer, supporting_checks([path])[0])
        for path in ("tools/test_flight_frames.py.bak", "tools/flight_frames_extra.py",
                     "tools/review_evidence/command.py", "tests/suites/sandbox/assembly_floor.json"):
            with self.subTest(path=path):
                self.assertNotIn(viewer, supporting_checks([path])[0])

    def test_offline_tools_and_the_inputs_they_read(self):
        examples = {
            "tools/test_board_reconcile.py": ("tools/board_reconcile.py", "tools/board.py", "tools/pulls.py",
                                              "tools/work/manifests.py"),
            "tools/test_package_inventory.py": ("tools/package_inventory.py", "tools/desktop.py"),
            "tools/test_registry_diff.py": ("tools/registry_diff.py", "tools/suites.py"),
        }
        for test, sources in examples.items():
            for path in (test, *sources):
                with self.subTest(path=path):
                    self.assertEqual(supporting_checks([path])[0].count(f"python3 -B {test}"), 1)

    def test_thermal_balance_suggests_model_and_controlled_replay(self):
        test = "verification/thermal_balance/test_balance.py"
        for path in (test, "verification/thermal_balance/balance.py", "verification/thermal_balance/check.py",
                     "verification/thermal_balance/observe.gd", "core/rigid/thermal.gd", "core/rigid/held_wall.gd"):
            with self.subTest(path=path):
                focused, formal = supporting_checks([path])
                self.assertEqual(focused.count(f"python3 -B {test}"), 1)
                self.assertIn("python3 tools/dev.py proof --only thermal_balance", formal)
                self.assertIn("python3 tools/dev.py proof --all --prove", formal)

    def test_fleet_and_verification_runners_do_not_share_commands(self):
        fleet = "tools/benchmarks/fleet/test_run.py"
        proof = "verification/test_run.py"
        for script, other in ((fleet, proof), (proof, fleet)):
            for path in (script, script.replace("test_run.py", "run.py")):
                with self.subTest(path=path):
                    focused, _ = supporting_checks([path])
                    self.assertIn(f"python3 -B {script}", focused)
                    self.assertNotIn(f"python3 -B {other}", focused)
        focused, _ = supporting_checks(["tools/benchmarks/other/test_run.py", fleet + ".bak"])
        self.assertFalse(any("test_run.py" in cmd for cmd in focused))

    def test_live_rerun_checks_the_shared_command_and_execution_hooks(self):
        hint = "python3 -B tools/test_live_check.py"
        for path in ("tools/live_check.py", "tools/test_live_check.py", "tools/check.py",
                     "tools/suites.py", "tools/first_failure.py"):
            with self.subTest(path=path):
                self.assertIn(hint, supporting_checks([path])[0])
        result = self.plan("--path", "tools/live_check.py", "tools/check.py", "tools/first_failure.py",
                           "docs/early-feedback.md", "tools/test_live_check.py")
        commands = result["commands"]
        self.assertFalse(result["checks_run"])
        self.assertEqual(commands["focused"].count(hint), 1)
        self.assertIn("python3 -B tools/test_check.py", commands["focused"])
        self.assertIn("python3 -B tools/test_first_failure.py", commands["focused"])
        self.assertIn("python3 -B tools/devtools/test_guide.py", commands["focused"])
        self.assertTrue(commands["integration"])

    def test_nested_tests_and_the_tools_they_cover(self):
        examples = {
            "exercise": "tools/devtools/exercise.py",
            "packet": "tools/devtools/packet.py",
            "quick": "tools/devtools/quick.py",
            "processes": "tools/work/ledger.py",
        }
        for name, source in examples.items():
            script = f"tools/devtools/test_{name}.py"
            direct = f"python3 -B {script}"
            for path in (script, source):
                with self.subTest(path=path):
                    checks, _ = supporting_checks([path])
                    self.assertIn(direct, checks)
                    if path.startswith("tools/devtools/"):
                        self.assertLess(checks.index(direct), checks.index("python3 tools/dev.py quick"))
        self.assertIn("python3 -B tools/devtools/test_processes.py", supporting_checks(["tools/work/claims.py"])[0])

    def test_offline_model_checks_are_distinct_and_keep_the_proof(self):
        for name, filename in (("claims", "test_claims.py"), ("coast", "test_check.py"),
                               ("propellant", "test_check.py")):
            folder = f"verification/{name}"
            test = f"{folder}/{filename}"
            for path in (test, f"{folder}/check.py"):
                with self.subTest(path=path):
                    checks, formal = supporting_checks([path])
                    matching = [cmd for cmd in checks if cmd.endswith("/" + filename)]
                    self.assertEqual(matching, [f"python3 -B {test}"])
                    self.assertIn(f"python3 -B {folder}/check.py", formal)
                    self.assertIn("python3 tools/dev.py proof --all --prove", formal)
        self.assertNotIn("python3 -B verification/staging/test_check.py",
                         supporting_checks(["verification/staging/check.py"])[0])
        guide, _ = supporting_checks(["verification/propellant/README.md"])
        self.assertIn("python3 -B tools/devtools/test_guide.py", guide)

    def test_mixed_change_starts_offline_before_journeys_and_sweep(self):
        plan = self.plan("--path", ENGINE, "tools/devtools/quick.py")
        focused = plan["commands"]["focused"]
        journey = focused.index("python3 tools/check.py --suite propulsion")
        self.assertLess(focused.index("python3 -B verification/propellant/test_check.py"), journey)
        self.assertLess(focused.index("python3 -B tools/devtools/test_quick.py"), journey)
        self.assertEqual(focused[-1], "python3 tools/dev.py quick")

    def test_candidate_only_test_names_do_not_supply_rerun_commands(self):
        names = ["tools/devtools/test_new $(candidate).py", "verification/coast/test_new draft.py",
                 "tools/test_new.py", "tools/test_live_check.py.bak"]
        plan = self.plan("--path", *names)
        self.assertEqual(plan["paths"], sorted(names))
        self.assertFalse(plan["checks_run"])
        commands = plan["commands"]
        self.assertNotIn("test_new", json.dumps(commands))
        self.assertNotIn("test_live_check", json.dumps(commands))
        self.assertIn("python3 -B verification/coast/test_check.py", commands["focused"])
        self.assertIn("python3 tools/dev.py quick", commands["focused"])

    def test_shared_replay_driver_keeps_all_controls_and_avoids_duplicate_commands(self):
        for driver in ("verification/replays.py", "verification/run.py"):
            with self.subTest(driver=driver):
                focused, _ = supporting_checks([driver])
                self.assertIn("python3 -B verification/test_replays.py", focused)
                self.assertIn("python3 -B verification/test_run.py", focused)
        commands = self.plan("--path", "verification/replays.py", "verification/run.py", "CONTRIBUTING.md",
                             "verification/berthing/model.py", "core/berthing/pair.gd")["commands"]
        self.assertIn("python3 -B verification/test_replays.py", commands["focused"])
        self.assertIn("python3 -B verification/test_run.py", commands["focused"])
        self.assertIn("python3 -B tools/devtools/test_guide.py", commands["focused"])
        self.assertIn("python3 tools/check.py --suite berthing", commands["focused"])
        self.assertEqual(commands["formal"].count("python3 tools/dev.py proof --all --prove"), 1)
        self.assertEqual(commands["formal"].count("python3 tools/dev.py proof --only berthing"), 1)

    def test_production_edits_and_observers_recommend_their_controlled_replay(self):
        examples = {
            "berthing": ("core/berthing/pair.gd", "core/flightline/runway.gd",
                         "client/flightline/checkpoint.gd", "verification/berthing/observe.gd"),
            "editor_history": ("core/drafting/plan.gd", "core/drafting/library.gd",
                               "verification/editor_history/model.py"),
        }
        for name, paths in examples.items():
            for path in paths:
                with self.subTest(path=path):
                    focused, formal = supporting_checks([path])
                    self.assertIn(f"python3 -B verification/{name}/test_model.py", focused)
                    self.assertIn(f"python3 tools/dev.py proof --only {name}", formal)
                    self.assertIn("python3 tools/dev.py proof --all --prove", formal)
                    if path == "core/flightline/runway.gd":
                        self.assertIn("python3 -B verification/staging/check.py", formal)

    def test_invalid_inputs_never_echo_private_data(self):
        for args in [
            ("--path", "/private-value/checkout/file"),
            ("--path", "../private-value"),
            ("--path", r"C:\private-value\file"),
            ("--path", "file:///private-value"),
            ("--path", "~name/private-value"),
            ("--path", ".git/private-value"),
            ("--invalid=/private-value",),
            ("--path", "private-value\x1b[2J"),
            ("--task", "private-value", "--path", SCREEN),
            ("--head", "private-value"),
            ("--path", SCREEN, "--base", "private-value"),
            ("--exact", "--base", "private-value"),
        ]:
            with self.subTest(args=args):
                self.assertNotIn("private-value", self.call(*args, error=True))

    def test_revision_and_task_expectations_cannot_be_overwritten(self):
        for option, valid in (("--task", "M50-01"), ("--base", "HEAD"), ("--head", "HEAD")):
            with self.subTest(option=option):
                scope = ["--path", SCREEN] if option == "--task" else (
                    ["--base", "HEAD"] if option == "--head" else [])
                error = self.call(*scope, option + "=private-value", option, valid, error=True)
                self.assertIn(option, error)
                self.assertNotIn("private-value", error)

    def test_select_a_local_example_before_unrelated_importers(self):
        plan = self.plan("--path", "core/rigid/craft.gd")
        self.assertIn("rigid", plan["focus"])
        self.assertIn("python3 -B verification/coast/check.py", plan["commands"]["formal"])
        self.assertIn("python3 -B verification/staging/check.py", plan["commands"]["formal"])


@unittest.skipUnless(shutil.which("git"), "Git is needed for revision examples")
class GitTests(ReviewCase):
    def put(self, path, value):
        target = self.root / path
        target.parent.mkdir(exist_ok=True, parents=True)
        target.write_text(value if isinstance(value, str) else json.dumps(value), encoding="utf-8")

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, text=True).strip()

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "example")
        return self.git("rev-parse", "HEAD")

    def setUp(self):
        tree = tempfile.TemporaryDirectory()
        self.addCleanup(tree.cleanup)
        self.root = Path(tree.name)
        env = patch.dict(os.environ, isolated_environment(), clear=True)
        root = patch.object(review, "ROOT", self.root)
        env.start()
        self.addCleanup(env.stop)
        root.start()
        self.addCleanup(root.stop)
        self.git("init", "-q")
        self.git("config", "user.name", "Example")
        self.git("config", "user.email", "example@example.invalid")
        self.put(ENGINE, "extends RefCounted")
        self.put(SCREEN, "extends Control")
        self.put("contexts/dynamics.json", dict(
            name="Dynamics", terms={}, owns="thrust", api={ENGINE: "Apply thrust"},
            scopes={"domain": ["core/rigid"]}, consumes={}, suites=["tanks"]))
        self.put("contexts/sandbox.json", dict(
            name="Sandbox", terms={}, owns="launch", api={},
            scopes={"presentation": ["client/sandbox"]}, consumes={"dynamics": "thrust"}, suites=["bay"]))
        self.put("docs/flight.md", "## SIM-01 · Thrust\n")
        self.put("tasks/flight.json", [
            dict(id="M1-01", goal="SIM-01", paths=["core/rigid"], needs=[], accept="Measure thrust",
                 evidence={"command": "private-value"}),
            dict(id="M1-02", goal="SIM-01", paths=[ENGINE], needs=["M1-01"], accept="Recover"),
        ])
        self.put(SCRIPT, f'const Engine = preload("res://{ENGINE}")')
        self.declaration = dict(suite="tanks", script="flight/tanks.gd",
                                phases=[dict(id="launch", checks=8), dict(id="restore", checks=4)],
                                screenshots={"thrust": "thrust.png"})
        self.put(MANIFEST, self.declaration)
        self.put("tests/bay.gd", "extends SceneTree")
        self.put("tests/suites/bay.json", dict(suite="bay", script="bay.gd",
                                               phases=[dict(id="bay", checks=3)]))
        self.base = self.commit()

    def test_clean_worktree_and_no_diff_are_explicit(self):
        for args in [(), ("--base", self.base, "--head", "HEAD")]:
            plan = self.plan(*args)
            self.assertEqual(plan["paths"], [])
            self.assertEqual(plan["focus"], {})
            self.assertFalse(any(plan["commands"].values()))
            self.assertIn("No changes", self.call(*args))

    def test_alternate_index_is_visible_without_revealing_the_location(self):
        private = self.root / ".git/private-index"
        with patch.dict(os.environ, GIT_INDEX_FILE=str(private)):
            plan = self.plan()
            self.assertIn("GIT_INDEX_FILE", " ".join(plan["gaps"]))
            self.assertNotIn("private-index", json.dumps(plan))
            self.assertEqual(self.plan("--base", self.base, "--head", "HEAD")["gaps"], [])

    def test_local_replacement_cannot_hide_changes_in_a_public_commit(self):
        self.put(ENGINE, "extends RefCounted\n# revised implementation")
        tip = self.commit()
        self.git("replace", tip, self.base)
        self.assertEqual(self.git("diff", "--name-only", self.base, tip), "")
        for mode in ([], ["--exact"]):
            with self.subTest(mode=mode):
                report = self.plan("--base", self.base, "--head", tip, *mode)
                self.assertEqual(report["comparison"]["head"], tip)
                self.assertEqual(report["paths"], [ENGINE])

    def test_source_archive_never_reads_an_enclosing_git_checkout(self):
        archive = self.root / "archive"
        for folder in ("tasks", "docs", "contexts", "tests", "client", "core"):
            shutil.copytree(self.root / folder, archive / folder)
        self.put("private-value", "unrelated parent change")
        with patch.object(review, "ROOT", archive):
            for args in [(), ("--base", self.base, "--head", "HEAD")]:
                with self.subTest(args=args):
                    error = self.call(*args, error=True)
                    self.assertIn("--path", error)
                    self.assertIn("source archive", error)
                    self.assertNotIn("private-value", error)
            with patch("subprocess.check_output", side_effect=AssertionError("Git ran for --path")):
                plan = self.plan("--path", ENGINE)
            self.assertEqual(plan["paths"], [ENGINE])
            self.assertIn("tanks", plan["focus"])

    def test_staged_unstaged_untracked_and_ignored_with_scope_overlap(self):
        self.put(".gitignore", "*.log\n")
        self.put("private-value.log", "ignored")
        self.put(ENGINE, "new")
        self.git("add", ENGINE)
        self.put(ENGINE, "extends RefCounted")  # Undo the staged edit in the worktree only.
        self.put(SCREEN, "worktree only")
        self.put("new area/engine note.md", "draft")
        result = self.call("--task", "M1-02", "--json")
        self.assertNotIn("private-value", result)
        plan = json.loads(result)
        self.assertEqual(plan["comparison"]["kind"], "worktree")
        self.assertEqual({row["source"] for row in plan["changes"] if row["path"] == ENGINE},
                         {"index", "worktree"})
        self.assertEqual(plan["paths"].count(ENGINE), 1)
        self.assertIn("new area/engine note.md", plan["paths"])
        self.assertIn(SCREEN, plan["outside_task"])
        self.assertEqual(plan["overlaps"][ENGINE], ["M1-01", "M1-02"])
        self.assertIn("python3 tools/check.py --rendered --suite tanks", plan["commands"]["focused"])

    def test_diverged_refs_rename_delete_and_untrusted_subject(self):
        self.git("mv", ENGINE, "client/sandbox/nozzle.gd")
        self.git("rm", "-q", SCRIPT, MANIFEST)
        self.put("tools/contexts.py", "open('NEVER', 'w').close()")
        self.put("tasks/flight.json", "private-value")
        self.put("contexts/sandbox.json", "private-value")
        self.put("tests/suites/new.json", dict(suite="$(private-value)", script="a.gd", phases=[]))
        subject = self.commit()
        self.git("checkout", "-q", "--detach", self.base)
        self.put("only-in-target", "target")
        target = self.commit()
        snapshot = self.git("status", "--porcelain")
        args = ("--base", target, "--head", subject)
        plan = self.plan(*args)
        self.assertEqual(plan["comparison"], dict(kind="merge-base", base=target, head=subject,
                                                  merge_base=self.base))
        self.assertNotIn("only-in-target", plan["paths"])
        self.assertIn("only-in-target", self.plan(*args, "--exact")["paths"])
        moved = next(row for row in plan["changes"] if row["status"] == "R")
        self.assertEqual((moved["previous"], moved["path"]), (ENGINE, "client/sandbox/nozzle.gd"))
        self.assertIn(SCRIPT, plan["paths"])
        self.assertEqual(plan["impact"]["direct"], ["dynamics", "sandbox"])
        self.assertIn("tanks", " ".join(plan["risks"]))
        self.assertNotIn("tanks", plan["focus"])
        self.assertIn("tests/suites/new.json", " ".join(plan["gaps"]))
        self.assertNotIn("private-value", json.dumps(plan))
        self.assertEqual(self.git("rev-parse", "HEAD"), target)
        self.assertEqual(self.git("status", "--porcelain"), snapshot)
        self.assertFalse((self.root / "NEVER").exists())

    def test_reduced_minimum_removed_phase_and_lost_image_in_index(self):
        self.put(MANIFEST, dict(self.declaration, phases=[dict(id="launch", checks=7)],
                                screenshots={}, rendered=["thrust"]))
        self.git("add", MANIFEST)
        self.put(MANIFEST, self.declaration)
        report = self.plan()
        risks = " ".join(report["risks"])
        for detail in ("launch", "8", "7", "restore", "thrust.png"):
            self.assertIn(detail, risks)
        self.assertIn("tanks", report["focus"])
        text = self.call()
        self.assertIn("tanks", text)
        self.assertIn("No checks run", text)

    def test_untracked_replacement_compares_against_the_staged_suite(self):
        self.put(MANIFEST, dict(self.declaration, phases=[
            dict(id="launch", checks=7), dict(id="restore", checks=4)]))
        self.git("add", MANIFEST)
        moved = "tests/suites/flight/renamed.json"
        (self.root / MANIFEST).rename(self.root / moved)
        self.put(moved, dict(self.declaration, phases=[dict(id="launch", checks=6)], screenshots={}))
        plan = self.plan()
        self.assertIn(dict(source="untracked", status="?", path=moved), plan["changes"])
        risks = " ".join(plan["risks"])
        for detail in ("index · tanks · launch minimum reduced from 8 to 7",
                       "worktree · tanks · launch minimum reduced from 7 to 6",
                       "phase restore removed", "capture thrust.png"):
            self.assertIn(detail, risks)
        self.assertNotIn("suite removed", risks)

    def test_duplicate_subject_suite_cannot_hide_a_lower_minimum(self):
        for copy in ("tests/suites/a.json", "tests/suites/z.json"):
            with self.subTest(copy=copy):
                self.put(MANIFEST, dict(self.declaration, phases=[dict(id="launch", checks=2)]))
                self.put(copy, self.declaration)
                subject = self.commit()
                self.git("checkout", "-q", "--detach", self.base)
                plan = self.plan("--base", self.base, "--head", subject)
                self.assertIn("duplicate suite tanks", " ".join(plan["gaps"]))
                self.assertIn("launch minimum reduced from 8 to 2", " ".join(plan["risks"]))
                self.assertNotIn("tanks", plan["focus"])
                self.assertNotIn("--suite tanks", " ".join(plan["commands"]["focused"]))

    def test_copy_conflicts_with_unchanged_suite_but_move_does_not(self):
        destination = "tests/suites/other.json"
        self.put(ENGINE, "changed")
        self.put(destination, dict(self.declaration, suite="TANKS"))
        copy = self.commit()
        self.git("checkout", "-q", "--detach", self.base)
        self.put(ENGINE, "changed")
        self.git("mv", MANIFEST, destination)
        move = self.commit()
        self.git("checkout", "-q", "--detach", self.base)
        duplicate = self.plan("--base", self.base, "--head", copy)
        renamed = self.plan("--base", self.base, "--head", move)
        self.assertIn("duplicate suite tanks", " ".join(duplicate["gaps"]))
        self.assertNotIn("tanks", duplicate["focus"])
        self.assertNotIn("duplicate suite", " ".join(renamed["gaps"]))
        self.assertIn("tanks", renamed["focus"])

    def test_bad_working_declaration_keeps_its_path_and_a_gap(self):
        self.put(MANIFEST, '{"suite": "private-value", "suite": "tanks"}')
        plan = self.plan()
        self.assertIn(MANIFEST, plan["paths"])
        self.assertIn(MANIFEST, " ".join(plan["gaps"]))
        self.assertNotIn("private-value", json.dumps(plan))

    def test_same_counts_cannot_hide_a_reordered_restore_or_renamed_capture(self):
        self.put(MANIFEST, dict(self.declaration, phases=self.declaration["phases"][::-1],
                                screenshots={"thrust": "replacement.png"}))
        subject = self.commit()
        self.git("checkout", "-q", "--detach", self.base)
        risks = " ".join(self.plan("--base", self.base, "--head", subject)["risks"])
        for detail in ("phase order", "launch", "restore", "thrust.png", "replacement.png"):
            self.assertIn(detail, risks)
        self.assertNotIn("reduced", risks)

    def test_nonprinting_capture_names_cannot_break_the_plain_report(self):
        for char in ("\ud800", "\u2028"):
            with self.subTest(code=ord(char)):
                self.put(MANIFEST, dict(self.declaration, screenshots={"thrust": char + "replacement.png"}))
                text = self.call()
                self.assertIn("capture renamed", text)
                self.assertNotIn(char, text)
                text.encode("utf-8")

    def test_regression_route_without_its_suite_is_a_gap(self):
        for path, suite, case in (
            ("client/program/palette.gd", "berthing_ui", "BERTH_UI.band.ports.1"),
            ("client/projection/chart.gd", "burn_surface", "PROJUI.burn_surface.globe.orbit"),
        ):
            with self.subTest(path=path):
                plan = self.plan("--path", path)
                self.assertNotIn(suite, plan["focus"])
                self.assertIn(case, " ".join(plan["gaps"]))

    def test_subject_addition_is_data_only_even_with_a_valid_suite_name(self):
        manifest = "tests/suites/flight/proposal.json"
        self.put(manifest, dict(suite="candidate", script="proposal.gd",
                                phases=[dict(id="proposed", checks=5)]))
        self.put("tests/proposal.gd", "extends SceneTree")
        subject = self.commit()
        self.git("checkout", "-q", "--detach", self.base)
        plan = self.plan("--base", self.base, "--head", subject)
        self.assertNotIn("candidate", json.dumps(plan["commands"]))
        self.assertIn(manifest, " ".join(plan["gaps"]))
        self.assertEqual(plan["impact"]["direct"], [])

    def test_git_path_controls_are_withheld_without_hiding_other_changes(self):
        if os.name == "nt":
            self.skipTest("Windows disallows control characters in file names")
        self.put("private-value\n\x1b[2J", "do not echo")
        self.put(SCREEN, "new")
        plan = self.plan()
        self.assertNotIn("private-value", json.dumps(plan))
        self.assertEqual(plan["paths"], [SCREEN])
        self.assertIn("withheld", " ".join(plan["gaps"]))

    def test_rename_retains_the_portable_side_and_a_gap(self):
        # A leading tilde is withheld by the planner but legal on Windows too.
        self.git("mv", SCRIPT, "~private-value.gd")
        staged = self.plan()
        subject = self.commit()
        removed = self.plan("--base", self.base, "--head", subject)
        restored = self.plan("--base", subject, "--head", self.base, "--exact")
        for plan, source, status in ((staged, "index", "D"), (removed, "revision", "D"),
                                     (restored, "revision", "A")):
            with self.subTest(source=source, status=status):
                self.assertEqual(plan["changes"], [dict(source=source, status=status, path=SCRIPT)])
                self.assertIn("withheld", " ".join(plan["gaps"]))
                self.assertNotIn("private-value", json.dumps(plan))
                if status == "D":
                    self.assertIn(SCRIPT, " ".join(plan["risks"]))

    def test_bad_revision_redacted_and_local_only(self):
        for value in ("private-value", "HEAD..HEAD", "--output=private-value", "HEAD:private-value"):
            error = self.call("--base=" + value, "--head", "HEAD", error=True)
            self.assertNotIn("private-value", error)
            self.assertNotIn("source archive", error)
            self.assertNotIn(str(self.root), error)
            self.assertFalse((self.root / "private-value").exists())


if __name__ == "__main__":
    unittest.main()
