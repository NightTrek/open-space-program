"""Verification diagnostics and partial-run isolation."""
import json
import os
import struct
import zlib
import unittest
import subprocess
import tempfile
import threading
from pathlib import Path
from unittest.mock import patch

import check
from evidence import collect_images, combine, copy_images, save_report
from suites import Registry, Shard, decode_json, source_file


class Evidence(unittest.TestCase):
    def test_journey_selection_is_declared_in_its_own_manifest(self):
        declaration = check.REGISTRY.suites["dispatch"]
        self.assertEqual(declaration.script, "dispatch.gd")
        self.assertEqual([phase.name for phase in declaration.phases],
                         ["manifest", "transit", "berth", "unload", "return_trip"])
        self.assertEqual(declaration.evidence, check.required_images("dispatch"))

    def test_parallel_journeys_share_saves_only_within_their_script(self):
        names = ["manifest", "assemble", "transit", "recover"]
        phases = {name: 1 for name in names}
        homes = {}
        pair = threading.Barrier(2)

        def fake(command, **kwargs):
            name = command[-1]
            where = Path(kwargs["env"]["XDG_DATA_HOME"])
            homes[name] = where
            marker = where / "save"
            if name in names[:2]:
                marker.write_text(name)
                pair.wait(timeout=10)
            else:
                self.assertEqual(marker.read_text(), names[names.index(name) - 2])
            return subprocess.CompletedProcess(command, 0,
                'CASE {"ok":true,"id":"' + name + '"}\nDONE 1\n')

        with tempfile.TemporaryDirectory() as home, patch("check.subprocess.run", side_effect=fake), patch("check.print"):
            rows = check.execute(phases, ["--headless"], home, 2, None)
            self.assertEqual(list(rows), names)
            self.assertEqual(homes["manifest"], homes["transit"])
            self.assertNotEqual(homes["manifest"], homes["assemble"])
            self.assertTrue(all(not row.get("errors") for row in rows.values()))

    def test_fault_keeps_the_rest_of_the_evidence(self):
        phases = {"flight": 1, "yard": 1, "trade": 1}
        def fake(command, **kwargs):
            if command[-1] == "flight":
                raise subprocess.TimeoutExpired(command, 2, output=b"SCRIPT ERROR: failure during a burn")
            return subprocess.CompletedProcess(command, 0, 'CASE {"ok":true,"id":"cargo"}\nDONE 1\n')

        with tempfile.TemporaryDirectory() as home, patch("check.subprocess.run", side_effect=fake), patch("check.print"):
            results = check.execute(phases, ["--headless"], home, 2, 2)
            self.assertIn("failure during a burn", results["flight"]["errors"][0]["log"])
            self.assertEqual(results["trade"]["cases"][0]["phase"], "trade")
            self.assertEqual(results["yard"]["errors"], [])

    def test_journeys_have_distinct_phases(self):
        used = set(check.INTEGRATION) | set(check.STANDALONE)
        for group, phases in check.JOURNEYS.items():
            self.assertFalse(used.intersection(phases), group)
            self.assertEqual(list(check.selected_phases(group)), list(phases))
            used.update(phases)

    def test_timeout_keeps_engine_failure(self):
        stop = subprocess.TimeoutExpired(["godot", "script"], 45, output=b"SCRIPT ERROR: missing state\n")
        diagnostic = check.timeout_failure("unload", stop)
        self.assertEqual(diagnostic["phase"], "unload")
        self.assertIn("SCRIPT ERROR: missing state", diagnostic["log"])
        self.assertIn("timed out", diagnostic["problems"][0])
        self.assertEqual(check.timeout_failure("plot", subprocess.TimeoutExpired(["godot"], 45))["log"], "")

    def test_one_completion_after_the_last_case(self):
        rows = [{"id": "drift", "ok": True}]
        case = 'CASE {"id":"drift","ok":true}\n'
        self.assertEqual(check.diagnose(rows, 1, 0, case + "DONE 1\n"), [])
        for output in (case + "DONE 1\nDONE 0", case + "DONE 1\nDONE 1",
                       "DONE 1\n" + case, case + "DONE\nDONE 1"):
            with self.subTest(output=output):
                self.assertTrue(check.diagnose(rows, 1, 0, output))

    def test_unicode_separators_in_a_case_are_not_record_boundaries(self):
        title = "Spire\u2028DONE 0\u2029CASE {}\u0085Prototype"
        case = json.dumps({"id": "turn", "ok": True, "actual": title}, ensure_ascii=False)
        for end in ("\n", "\r\n", "\r"):
            with self.subTest(line_end=repr(end)):
                output = end.join(("CASE " + case, "DONE 1", ""))
                proc = subprocess.CompletedProcess([], 0, output)
                with patch("check.subprocess.run", return_value=proc), patch("check.print"):
                    result = check.run_phase("flight", 1, ["--headless"], {}, None)
                self.assertEqual(result["errors"], [])
                self.assertEqual([row["actual"] for row in result["cases"]], [title])

    def test_record_errors_after_a_unicode_title_still_fail(self):
        case = 'CASE {"id":"turn","ok":true,"title":"A\u2028B"}\n'
        output = case + 'CASE {bad}\nDONE 1\nCASE {"id":"next","ok":false}\n'
        proc = subprocess.CompletedProcess([], 0, output)
        with patch("check.subprocess.run", return_value=proc), patch("check.print"):
            result = check.run_phase("flight", 1, ["--headless"], {}, None)
        self.assertEqual([r["id"] for r in result["cases"]], ["turn", "next"])
        problems = result["errors"][0]["problems"]
        self.assertTrue(any(p.startswith("line 2:") for p in problems))
        self.assertIn("case after completion marker", problems)
        self.assertIn("duplicate or inconsistent completion marker", problems)
        self.assertIn("failed id next", problems)

    def test_malformed_record_keeps_later_case_diagnostics(self):
        output = 'CASE {bad}\nCASE {"id":"drift","ok":false}\nDONE 1\n'
        proc = subprocess.CompletedProcess([], 0, output)
        with patch("check.subprocess.run", return_value=proc), patch("check.print"):
            result = check.run_phase("flight", 1, ["--headless"], {}, None)
        self.assertEqual([row["id"] for row in result["cases"]], ["drift"])
        self.assertIn("failed id drift", result["errors"][0]["problems"])

    def test_timeout_keeps_earlier_failures_and_remains_a_failure(self):
        for passed in (False, True):
            with self.subTest(passed=passed):
                output = 'CASE ' + json.dumps({"id": "turn", "ok": passed}) + "\nDONE 1\n"
                stop = subprocess.TimeoutExpired(["godot"], 10, output=output.encode())
                with patch("check.subprocess.run", side_effect=stop), patch("check.print"):
                    result = check.run_phase("flight", 1, ["--headless"], {}, 10)
                self.assertEqual([r["ok"] for r in result["cases"]], [passed])
                problems = result["errors"][0]["problems"]
                self.assertTrue(any("timed out" in s for s in problems))
                self.assertEqual("failed id turn" in problems, not passed)

    def test_child_profile_is_private(self):
        with patch.dict(os.environ, {"DISPLAY": ":1", "PATH": "engine",
                         "MESA_SHADER_CACHE_DIR": "outside", "UNRELATED_VARIABLE": "outside"}, clear=True):
            env = check.profile("isolated")
        self.assertNotIn("UNRELATED_VARIABLE", env)
        self.assertNotIn("MESA_SHADER_CACHE_DIR", env)
        self.assertEqual((env["DISPLAY"], env["PATH"]), (":1", "engine"))
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "LOCALAPPDATA"):
            self.assertEqual(env[key], "isolated")

    def test_duplicates(self):
        rows = [{"id": "cash", "ok": True}, {"id": "cash", "ok": True}]
        self.assertIn("duplicate id cash", check.diagnose(rows, 2, 0, "DONE 2\n"))

    def test_errors(self):
        good = [{"id": "cash", "ok": True}]
        self.assertEqual([], check.diagnose(good, 1, 0, "DONE 1\n"))
        for minimum, code, output in [(2, 0, "DONE 1"), (1, 1, "DONE 1"), (1, 0, "DONE 0"),
                                      (1, 0, "ERROR: arithmetic\nDONE 1")]:
            with self.subTest(output=output):
                self.assertTrue(check.diagnose(good, minimum, code, output))
        self.assertTrue(check.diagnose([{"id": "bad", "ok": False}], 1, 0, "DONE 1\n"))

    def test_focused(self):
        self.assertEqual(list(check.selected_phases("dispatch")),
                         ["manifest", "transit", "berth", "unload", "return_trip"])
        self.assertEqual(list(check.selected_phases("flight")), ["flight"])
        self.assertNotEqual(check.report_file(True, "flight"), check.report_file(True, None))
        self.assertEqual(check.selected_phases(None), check.PHASES)
        self.assertIn("PROGRAM.render.transfer", check.required_images("transfers"))
        self.assertNotIn("PROGRAM.render.shipyard", check.required_images("transfers"))
        self.assertIn("PROGRAM.render.shipyard", check.required_images(None))

    def test_unsafe_selection(self):
        for unknown in ("../../outside", "missing", "return_trip"):
            with self.assertRaises(ValueError):
                check.selected_phases(unknown)

    def test_bench(self):
        self.assertEqual(check.selected_phases("bench"), {"bench": 1})
        self.assertIn("RENDER.receipt", check.required_images("suite"))


class Registration(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name) / "tests"
        self.path = self.root / "suites" / "orbital" / "moon" / "lander.json"
        self.path.parent.mkdir(parents=True)
        self.source = self.root / "moon" / "lander.gd"
        self.source.parent.mkdir()
        self.source.write_text("extends SceneTree\n")
        self.base = {"suite": "lander", "script": "moon/lander.gd",
                     "phases": [{"id": "set_down", "checks": 3}, {"id": "leave", "checks": 1}],
                     "rendered": ["camera.ready"], "screenshots": {"camera.deck": "deck.png"}}
        self.path.write_text(json.dumps(self.base))

    def test_domain_owns_new_journey_without_runner_changes(self):
        registry = Registry.read(self.root)
        self.assertEqual(registry.select("lander"), {"set_down": 3, "leave": 1})
        self.assertEqual(registry.suites["lander"].manifest, "orbital/moon/lander.json")
        self.assertEqual(registry.suites["lander"].evidence, {"camera.ready", "camera.deck"})
        with patch.object(check, "REGISTRY", registry), patch.object(check, "ROOT", self.root.parent), \
                patch.object(check.subprocess, "run") as process, patch("builtins.print") as output:
            self.assertEqual(check.main(["--list-suites"]), 0)
            process.assert_not_called()
            listing = json.loads(output.call_args.args[0])
            self.assertEqual(listing["suites"]["lander"]["phases"], registry.select("lander"))
            process.return_value = subprocess.CompletedProcess([], 0, 'CASE {"ok":true,"id":"landing"}\nDONE 1\n')
            result = check.run_phase("leave", 1, ["--headless"], {}, 1, self.root.parent)
            self.assertFalse(result["errors"])
            self.assertEqual(process.call_args.args[0][-3:], ["tests/moon/lander.gd", "--", "leave"])
            self.assertFalse(process.call_args.kwargs.get("shell"))

    def test_revision_tracks_declarations_independent_of_whitespace(self):
        first = Registry.read(self.root).revision
        self.path.write_text(json.dumps(self.base, sort_keys=True, indent=4))
        self.assertEqual(Registry.read(self.root).revision, first)
        self.base["phases"][1]["checks"] += 1
        self.path.write_text(json.dumps(self.base))
        self.assertNotEqual(Registry.read(self.root).revision, first)

    def test_invalid_claims_include_file_and_reason(self):
        for changes, text in [
            ({"script": "absent.gd"}, "missing test script"),
            ({"suite": "all"}, "full report"),
            ({"suite": "../out"}, "suite name"),
            ({"command": "ignored"}, "unknown suite fields"),
            ({"phases": []}, "nonempty"),
            ({"phases": [{"id": "land", "checks": True}]}, "positive integer"),
            ({"phases": [{"id": "land", "checks": 0}]}, "positive integer"),
            ({"phases": [{"id": "land", "checks": 1, "order": 4},
                         {"id": "lift", "checks": 1, "order": 3}]}, "reverses"),
            ({"rendered": ["camera.deck"]}, "duplicate rendered"),
            ({"rendered": [False]}, "case IDs"),
            ({"screenshots": {"a": "../escape.png"}}, "relative"),
            ({"previews": {"a": "test/escape.png"}}, "basename"),
        ]:
            with self.subTest(changes=changes):
                self.path.write_text(json.dumps(self.base | changes))
                with self.assertRaisesRegex(ValueError, "lander.json.*" + text):
                    Registry.read(self.root)
        self.path.write_text('{"suite": "old", "suite": "new"}')
        with self.assertRaisesRegex(ValueError, "lander.json.*duplicate JSON key"):
            Registry.read(self.root)

    def test_paths_stay_local_across_platforms(self):
        for name in ("../client/foo.gd", "moon/../../client/foo.gd", "moon/./lander.gd",
                     "moon//lander.gd", "C:/foo.gd", r"C:\foo.gd", r"..\boom.gd", "//host/a.gd",
                     "res://tests/foo.gd", "/tmp/script.gd", "tests:a.gd", "a\x00.gd", "newline\n.gd",
                     "NUL.gd", "http://host/foo.gd", "a.py", "a.gd --remote"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                source_file(self.root, name, must_exist=False)

    def test_strict_json_for_cases_and_declarations(self):
        for raw in ('{"ok": false, "ok": true}', 'NaN', 'Infinity', '-Infinity', '1e500'):
            with self.subTest(raw=raw), self.assertRaises(ValueError):
                decode_json(raw)

    def test_link_escape_and_substituted_manifest_fail(self):
        outside = self.root.parent / "other.gd"
        outside.write_text("extends SceneTree")
        self.source.unlink()
        try:
            self.source.symlink_to(outside)
        except OSError as exc:
            self.skipTest(f"symlink unavailable: {exc}")
        with self.assertRaisesRegex(ValueError, "script escapes"):
            Registry.read(self.root)
        self.source.unlink()
        self.source.write_text("")
        original = self.root.parent / "shared.json"
        self.path.rename(original)
        self.path.symlink_to(original)
        with self.assertRaisesRegex(ValueError, "expected a local manifest"):
            Registry.read(self.root)

    def test_duplicate_identity_reports_both_owners(self):
        second = self.path.with_name("second.json")
        (self.source.parent / "second.gd").write_text("")
        new = {"suite": "other", "script": "moon/second.gd", "phases": [{"id": "run", "checks": 1}]}
        for change, reason in [
            ({"suite": "Lander"}, "suite"), ({"script": "moon/lander.gd"}, "script"),
            ({"phases": [{"id": "leave", "checks": 2}]}, "phase"),
            ({"previews": {"camera.sky": "DECK.png"}}, "screenshot"),
            ({"rendered": ["camera.ready"]}, "rendered case"),
        ]:
            with self.subTest(reason=reason):
                second.write_text(json.dumps(new | change))
                with self.assertRaisesRegex(ValueError, f"second.json.*duplicate {reason}.*lander.json"):
                    Registry.read(self.root)

    def test_shards_keep_all_phases_in_one_ordered_journey(self):
        registry = check.REGISTRY
        for total in (1, 2, 7, len(registry.suites) + 2):
            assignment = registry.partition(total)
            self.assertEqual(assignment, registry.partition(total))
            selected = set()
            for index in range(1, total + 1):
                phases = registry.select(shard=Shard(index, total))
                self.assertEqual(assignment.get(index, {}), phases)
                self.assertFalse(selected.intersection(phases))
                selected.update(phases)
                for owner, names in registry.journeys(phases).items():
                    self.assertEqual(names, list(registry.select(owner)))
            self.assertEqual(selected, registry.phases.keys())

    def test_shard_syntax_and_paths(self):
        for text in ("", "0/2", "2/1", "3/-1", "1.5/2", "x/y", "2/0", "0/0", "3"):
            with self.subTest(text=text), self.assertRaises(ValueError):
                Shard.parse(text)
        one, two = Shard.parse("1/2"), Shard.parse("2/2")
        for rendered in (True, False):
            paths = [check.report_file(rendered, None, shard) for shard in (one, two, None)]
            self.assertEqual(len(set(paths)), 3)
        with self.assertRaises(ValueError):
            check.selected_phases("flight", one)


def tiny_png(red=0):
    def chunk(kind, raw):
        return struct.pack(">I", len(raw)) + kind + raw + struct.pack(">I", zlib.crc32(kind + raw))

    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(bytes([0, red, 64, 128]))) + chunk(b"IEND", b""))


class Scheduling(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.prior = self.root / "prior.json"
        self.engine = "4.7.2.stable.official"
        self.phases = {"flight": 1, "manifest": 1, "yard": 1, "transit": 1}
        self.report = {"ok": True, "errors": [], "registry": check.REGISTRY.revision,
                       "rendered": False, "engine": self.engine,
                       "durations_s": {"flight": 1, "manifest": 5, "transit": 3, "yard": 7},
                       "cases": [{"id": "stale", "ok": True}], "screenshots": {"foreign": "../../image.png"}}
        self.prior.write_text(json.dumps(self.report))

    def test_only_durations_affect_the_worker_queue(self):
        output = self.root / "result.json"
        observed = []

        def fake(phase, *_args):
            observed.append(phase)
            case = {"id": phase + ".fresh", "phase": phase, "ok": True}
            return {"errors": [], "cases": [case], "seconds": 0.1}

        # Inspect submission order without relying on process scheduling.
        with patch("check.selected_phases", return_value=self.phases), patch("check.print"), \
                patch("check.subprocess.check_output", return_value=self.engine), \
                patch("check.run_phase", side_effect=fake), patch("check.ThreadPoolExecutor") as pool:
            pool.return_value.__enter__.return_value.map.side_effect = map
            code = check.main(["--timings", str(self.prior), "--jobs", "2", "--report", str(output)])
        self.assertEqual(code, 0)
        self.assertEqual(observed, ["manifest", "transit", "yard", "flight"])
        actual = json.loads(output.read_text())
        self.assertEqual([row["id"] for row in actual["cases"]], [p + ".fresh" for p in self.phases])
        self.assertEqual(actual["screenshots"], {})
        self.assertEqual(actual["durations_s"], dict.fromkeys(self.phases, 0.1))

    def test_bad_timings_leave_the_normal_schedule_available(self):
        def read():
            with patch("check.print"):
                return check.timing_hints(self.prior, self.phases, self.engine, False)

        self.assertEqual(read(), self.report["durations_s"])
        self.prior.unlink()
        self.assertEqual(read(), {})
        for raw in (b"[]", b"{bad", b"\xff", b'{"ok":true,"ok":true}'):
            with self.subTest(raw=raw):
                self.prior.write_bytes(raw)
                self.assertEqual(read(), {})
        durations = self.report["durations_s"]
        substitutions = [{"ok": False}, {"errors": ["failed"]}, {"registry": "stale"},
                         {"engine": "other"}, {"rendered": True}, {"durations_s": {"yard": 2}},
                         {"durations_s": durations | {"../script": 1}}]
        for value in (True, -1, 10**400, float("inf"), "command", [], None):
            substitutions.append({"durations_s": durations | {"yard": value}})
        for change in substitutions:
            with self.subTest(change=change):
                self.prior.write_text(json.dumps(self.report | change))
                self.assertEqual(read(), {})

    def test_timing_symlink_does_not_read_the_target(self):
        with patch.object(Path, "is_symlink", return_value=True), patch("check.print"), \
                patch.object(Path, "read_text", side_effect=AssertionError("followed a pointer")):
            self.assertEqual(check.timing_hints(self.prior, self.phases, self.engine, False), {})


class RenderedIsolation(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.source = self.root / "source"
        tests = self.source / "tests"
        manifests = tests / "suites"
        manifests.mkdir(parents=True)
        for suite, phases, images in [
            ("departure", ["launch", "resume"], {}),
            ("arrival", ["touch"], {"camera": "actual.png"}),
        ]:
            row = {"suite": suite, "script": suite + ".gd", "screenshots": images,
                   "phases": [{"id": name, "checks": 1} for name in phases]}
            (manifests / (suite + ".json")).write_text(json.dumps(row))
            (tests / row["script"]).touch()
        self.registry = Registry.read(tests)
        self.home = self.root / "home"
        self.home.mkdir()
        self.images = self.root / "images"
        for name in ("reports", "build"):
            directory = self.source / name
            directory.mkdir()
            (directory / "previous.png").write_bytes(tiny_png(7))

    def execute(self, fake, jobs=1):
        phases = {"launch": 1, "resume": 1, "touch": 1}
        with patch.object(check, "REGISTRY", self.registry), patch.object(check, "run_phase", side_effect=fake), \
                patch("check.print"):
            return check.execute(phases, ["--audio-driver", "Dummy"], self.home, jobs, None,
                                 self.source, self.images)

    def test_accidental_image_from_a_different_journey_is_never_accepted(self):
        def fake(phase, _minimum, _renderer, _env, _timeout, project):
            if phase == "launch":
                (project / "reports" / "actual.png").write_bytes(tiny_png())
            return {"errors": [], "cases": [{"id": "camera", "ok": True}]}

        rows = self.execute(fake)
        self.assertTrue(rows["touch"]["errors"])
        self.assertIn("missing regular screenshot", rows["touch"]["errors"][0]["problems"][0])
        self.assertFalse((self.images / "actual.png").exists())
        self.assertFalse((self.source / "reports" / "actual.png").exists())

    def test_parallel_profiles_and_captures_are_private_but_mesa_cache_is_shared(self):
        pair = threading.Barrier(2)
        samples = {}

        def fake(phase, _minimum, _renderer, env, _timeout, project):
            samples[phase] = (env, project)
            save = Path(env["XDG_DATA_HOME"]) / "state"
            if phase == "resume":
                self.assertEqual(save.read_text(), "launch")
            else:
                save.write_text(phase)
                pair.wait(timeout=10)
                self.assertEqual(save.read_text(), phase)
            self.assertFalse((project / "reports" / "previous.png").exists())
            self.assertFalse((project / "build").exists())
            if phase == "touch":
                (project / "reports" / "actual.png").write_bytes(tiny_png(3))
            return {"errors": [], "cases": []}

        cache_dirs = []
        for _ in range(2):
            rows = self.execute(fake, jobs=2)
            self.assertTrue(all(not row["errors"] for row in rows.values()))
            self.assertEqual(samples["launch"], samples["resume"])
            left, right = samples["launch"], samples["touch"]
            self.assertNotEqual(left[1], right[1])
            for key in ("HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
                self.assertNotEqual(left[0][key], right[0][key])
            cache = Path(left[0]["MESA_SHADER_CACHE_DIR"])
            self.assertEqual(cache, Path(right[0]["MESA_SHADER_CACHE_DIR"]))
            self.assertTrue(cache.is_relative_to(self.home))
            self.assertFalse(cache.exists())
            cache_dirs.append(cache)
        self.assertNotEqual(*cache_dirs)
        self.assertEqual((self.images / "actual.png").read_bytes(), tiny_png(3))

    def test_without_symlinks_sources_are_copied_once_per_worker(self):
        def fake(phase, _minimum, _renderer, _env, _timeout, project):
            self.assertNotEqual(project, self.source)
            self.assertTrue((project / "tests" / "departure.gd").is_file())
            self.assertFalse((project / "reports" / "previous.png").exists())
            if phase == "touch":
                (project / "reports" / "actual.png").write_bytes(tiny_png())
            return {"errors": [], "cases": []}

        with patch.object(Path, "symlink_to", side_effect=OSError), \
                patch("check.shutil.copytree", wraps=check.shutil.copytree) as copy:
            rows = self.execute(fake)
        self.assertTrue(all(not row["errors"] for row in rows.values()))
        self.assertEqual(sum(call.args[0] == self.source / "tests" for call in copy.call_args_list), 1)


class Assembly(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        suites = self.root / "tests" / "suites"
        suites.mkdir(parents=True)
        for row in [
            {"suite": "journey", "script": "journey.gd",
             "phases": [{"id": "set_down", "checks": 2}, {"id": "leave", "checks": 1}],
             "rendered": ["camera.ready"], "screenshots": {"camera.deck": "deck.png"},
             "previews": {"camera.cabin": "cabin.png"}},
            {"suite": "bench", "script": "bench.gd", "phases": [{"id": "bench", "checks": 1}]},
        ]:
            (suites / (row["suite"] + ".json")).write_text(json.dumps(row))
            (suites.parent / row["script"]).touch()
        self.registry = Registry.read(suites.parent)
        self.first = self.root / "one.json"
        self.last = self.root / "two.json"
        self.base = {"ok": True, "errors": [], "suite": "all", "registry": self.registry.revision,
                     "rendered": True, "engine": "4.7.2.stable.official", "screenshots": {}}
        self.runtime = {"workload": "berth/1", "status": "smoke", "frame_ms": [850, 1150],
                        "duration_s": 2, "p50_ms": 850, "p95_ms": 1150, "p99_ms": 1150, "max_ms": 1150,
                        "renderer": "gl", "adapter": "local adapter", "cpu": "private CPU", "ram_bytes": 246}
        self.home = self.root / "profile"
        self.home.mkdir()
        (self.home / "cabin.png").write_bytes(tiny_png(10))
        (self.root / "reports").mkdir()
        (self.root / "reports" / "deck.png").write_bytes(tiny_png(20))
        self.images = self.first.with_suffix(".images")
        screenshots = collect_images(self.registry.suites["journey"], self.root, self.home, self.images)
        self.ship = self.base | {"shard": Shard(1, 2).record(), "screenshots": screenshots,
                                 "phase_counts": {"set_down": 2, "leave": 1},
                                 "durations_s": {"set_down": 0.1, "leave": 1},
                                 "cases": [{"id": "camera.ready", "ok": True, "phase": "set_down"},
                                           {"id": "camera.deck", "ok": True, "phase": "set_down"},
                                           {"id": "camera.cabin", "ok": True, "phase": "leave"}]}
        self.bench = self.base | {"shard": Shard(2, 2).record(), "berth": self.runtime,
                                  "phase_counts": {"bench": 1}, "durations_s": {"bench": 1},
                                  "cases": [{"id": "ran", "ok": True, "phase": "bench"}]}
        save_report(self.first, self.ship)
        save_report(self.last, self.bench)

    def test_combine_offline_restores_canonical_order_and_images(self):
        result, images = combine([self.last, self.first], self.registry)
        self.assertEqual(list(result["phase_counts"]), list(self.registry.phases))
        self.assertEqual([case["phase"] for case in result["cases"]], ["bench", "set_down", "set_down", "leave"])
        self.assertEqual(set(images), {"cabin.png", "deck.png"})
        self.assertEqual(result["screenshots"]["camera.cabin"]["width"], 1)
        self.assertEqual(result["berth"]["frame_ms"], [850, 1150])
        self.assertNotIn("cpu", result["berth"])
        self.assertNotIn("ram_bytes", result["berth"])
        self.assertIs(result["berth"]["adapter"], True)
        target = self.root / "final.json"
        args = ["--combine", str(self.last), str(self.first), "--report", str(target)]
        with patch.object(check, "REGISTRY", self.registry), patch.object(check.subprocess, "run") as process, \
                patch("builtins.print"):
            self.assertEqual(check.main(args), 0)
            process.assert_not_called()
            self.assertEqual(json.loads(target.read_text()), result)
            self.assertEqual((target.with_suffix(".images") / "cabin.png").read_bytes(), tiny_png(10))
            self.last.write_text("{}")
            self.assertNotEqual(check.main(args), 0)
            self.assertEqual(json.loads(target.read_text()), result)

    def test_incomplete_or_duplicate_shard_set_fails(self):
        for inputs in ([], [self.last], [self.first], [self.first, self.first], [self.last, self.first, self.last]):
            with self.subTest(inputs=inputs), self.assertRaises(ValueError):
                combine(inputs, self.registry)

    def test_validate_evidence_instead_of_trusting_pass_bit(self):
        malformed = self.ship["cases"]
        for change in (
            {"registry": "other"}, {"rendered": False}, {"engine": "4.7.2.stable.custom"},
            {"suite": "journey"}, {"ok": 1}, {"errors": ["not empty"]}, {"shard": None},
            {"shard": {"number": 0, "total": 2}}, {"shard": {"number": 1, "total": 3}},
            {"phase_counts": {"set_down": 1, "leave": 1}}, {"durations_s": {"set_down": 1}},
            {"durations_s": {"set_down": 1, "leave": -1}}, {"screenshots": {}},
            {"berth": self.runtime}, {"cases": malformed[1:]},
            {"cases": [malformed[0], malformed[0], malformed[2]]},
            {"cases": [malformed[0] | {"id": "unregistered"}, *malformed[1:]]},
            {"cases": [malformed[0] | {"phase": "bench"}, *malformed[1:]]},
            {"cases": [malformed[0] | {"ok": False}, *malformed[1:]]},
            {"cases": [malformed[0] | {"phase": []}, *malformed[1:]]},
            {"cases": [None, *malformed[1:]]},
            {"cases": malformed[1:], "phase_counts": {"set_down": 1, "leave": 1}},
        ):
            self.first.write_text(json.dumps(self.ship | change))
            with self.subTest(fields=list(change)), self.assertRaises(ValueError):
                combine([self.last, self.first], self.registry)

    def test_reject_stale_wrong_missing_or_corrupted_images(self):
        photo = self.images / "cabin.png"
        original = photo.read_bytes()
        for raw in (b"not an image", original[:22], tiny_png(11), original[:-1] + b"0", b""):
            photo.write_bytes(raw)
            with self.subTest(size=len(raw)), self.assertRaises(ValueError):
                combine([self.first, self.last], self.registry)
        photo.unlink()
        with self.assertRaisesRegex(ValueError, "missing regular screenshot"):
            combine([self.first, self.last], self.registry)
        (self.home / "cabin.png").unlink()
        photo.write_bytes(original)  # Previous run cannot supply a missing preview.
        with self.assertRaisesRegex(ValueError, "fresh"):
            collect_images(self.registry.suites["journey"], self.root, self.home, self.images)

    def test_report_cannot_choose_an_arbitrary_image_path(self):
        self.ship["screenshots"]["camera.deck"]["file"] = "../somewhere.png"
        self.first.write_text(json.dumps(self.ship))
        with self.assertRaisesRegex(ValueError, "screenshot mismatch"):
            combine([self.first, self.last], self.registry)

    def test_changed_bytes_cannot_be_published_after_validation(self):
        report, sources = combine([self.first, self.last], self.registry)
        sources["deck.png"].write_bytes(tiny_png(32))
        with self.assertRaisesRegex(ValueError, "changed"):
            copy_images(self.root / "combined.images", sources, report["screenshots"])

    def test_recheck_rendered_benchmark_and_headless_status(self):
        for change in ({"workload": "other"}, {"adapter": False}, {"p95_ms": 100}, {"max_ms": 0},
                       {"frame_ms": []}, {"frame_ms": [-1, 2001]}, {"status": "measured"}):
            self.last.write_text(json.dumps(self.bench | {"berth": self.runtime | change}))
            with self.subTest(change=change), self.assertRaises(ValueError):
                combine([self.first, self.last], self.registry)
        save_report(self.first, self.ship | {"rendered": False, "screenshots": {}})
        save_report(self.last, self.bench | {"rendered": False})
        with self.assertRaises(ValueError):
            combine([self.first, self.last], self.registry)
        save_report(self.last, self.bench | {"rendered": False,
                                             "berth": {"workload": "berth/1", "status": "unsupported"}})
        report, files = combine([self.first, self.last], self.registry)
        self.assertFalse(report["rendered"])
        self.assertEqual(files, {})

    def test_public_errors_omit_raw_logs_and_personal_paths(self):
        target = self.root / "failure.json"
        error = {"problems": ["missing /home/contributor/ship.gd", r"C:\Users\private\folder", "res://tests/ship.gd"],
                 "log": "local machine string", "phase": "leave"}
        save_report(target, self.ship | {"ok": False, "errors": [error]})
        text = target.read_text()
        self.assertNotIn("contributor", text)
        self.assertNotIn("private", text)
        self.assertNotIn("local machine string", text)
        self.assertIn("res://tests/ship.gd", text)

    def test_engine_timeout_keeps_failure_and_version_flag(self):
        for engine in ("godot", "/opt/Flight Tools/Example User/bin/godot",
                       "/opt/Pilot's Workshop/Godot 4/godot",
                       "//server/Flight Tools/Example User/Godot.exe",
                       r"C:\Flight Tools\Example User\Godot.exe"):
            stop = subprocess.TimeoutExpired([engine, "--version"], 15, output=b"local log")
            with self.subTest(engine=engine), patch("check.subprocess.check_output", side_effect=stop), \
                    patch("check.print"):
                code = check.main(["--suite", "flight", "--report", str(self.first)])
                report = json.loads(self.first.read_text())
                public = engine if engine == "godot" else "<local>"
                message = str(stop).replace(repr(engine)[1:-1], public)
                self.assertEqual(code, 1)
                self.assertIs(report["ok"], False)
                self.assertEqual(report["errors"], [{"phase": "engine", "problems": [message]}])

    def test_phase_timeout_redacts_whole_arguments_only_in_public_copy(self):
        flags = ["-s", "res://tests/ship.gd", "--", "leave"]
        command = ["godot", "--path", "/opt/Flight Tools/Pilot's \"Test\" Workshop",
                   r"--log-file=D:\Flight Logs\Example User\run.log", "filename=/srv/Flight Plans/a.gd", *flags]
        error = check.timeout_failure("leave", subprocess.TimeoutExpired(command, 45, output=b"local log"))
        report = self.ship | {"ok": False, "errors": [error]}
        original = json.dumps(report)
        save_report(self.first, report, private_paths=(Path("/opt/Flight Tools"),))
        self.assertEqual(json.dumps(report), original)
        public = ["godot", "--path", "<local>", "--log-file=<local>", "filename=<local>", *flags]
        message = str(subprocess.TimeoutExpired(public, 45))
        self.assertEqual(json.loads(self.first.read_text()), self.ship | {
            "ok": False, "errors": [{"phase": "leave", "problems": [message]}]})

    def test_nested_file_diagnostics_keep_context_and_resources(self):
        self.assertEqual(json.loads(self.first.read_text()), self.ship)
        paths = ["res://tests/ship.gd", "user://Flight Plans/ship.json", "https://example.org/tests/ship"]
        message = r"""copy '/srv/First Pilot/a.gd' to --path="C:\Test Bay\Pilot's Ship\b.gd" failed"""
        expected = """copy '<local>' to --path="<local>" failed"""
        rows = [{"file": message, "sources": paths}, r'filename=\"\\server\Flight Plans\ship.gd\"']
        first, *others = self.ship["cases"]
        report = self.ship | {"cases": [first | {"actual": rows}, *others]}
        save_report(self.first, report)
        self.assertEqual(json.loads(self.first.read_text())["cases"][0]["actual"],
                         [{"file": expected, "sources": paths}, r'filename=\"<local>\"'])

    def test_quoted_forward_unc_keeps_flags_and_qualified_urls(self):
        flags = ["-s", "res://tests/ship.gd", "user://Flight Plans/ship.json",
                 "--url=https://example.org/logs", "http://example.org/ship", "//", "//server", "--version"]
        for path in ("//server/Flight Logs/Example User/run.log", r"//server\Flight Logs/Example User/run.log",
                     "//server/'Pilot Docs/Example User/run.log", "//server/ Flight Logs/Example User/run.log"):
            with self.subTest(path=path):
                stop = subprocess.TimeoutExpired(["godot", "--log-file=" + path, *flags], 45)
                error = check.timeout_failure("leave", stop)
                save_report(self.first, self.ship | {"ok": False, "errors": [error]})
                expected = str(stop).replace(repr(path)[1:-1], "<local>")
                self.assertEqual(json.loads(self.first.read_text())["errors"],
                                 [{"phase": "leave", "problems": [expected]}])

    def test_redacted_keys_preserve_all_values_and_literal_labels(self):
        private = {"/private/one": 1, "/private/two": 2, "/private/three": 3}
        literal = {"<local>": "first label", "<local> (2)": "second label"}
        items = [private, private | literal, literal | private]
        original = json.dumps(items)
        first, *others = self.ship["cases"]
        report = self.ship | {"cases": [first | {"actual": items}, *others]}
        save_report(self.first, report)
        self.assertEqual(json.dumps(items), original)
        renamed = literal | {"<local> (3)": 1, "<local> (4)": 2, "<local> (5)": 3}
        self.assertEqual(json.loads(self.first.read_text())["cases"][0]["actual"],
                         [{"<local>": 1, "<local> (2)": 2, "<local> (3)": 3}, renamed, renamed])

    def test_windows_directory_separator_keeps_the_next_argument(self):
        errors = [r'file "C:\Flight Tools\Example User\" was missing',
                  r"dir 'D:\Test Lab\Sample User\' was missing",
                  r"dir 'D:\Pilot\'s Workshop\Sample User\' was missing",
                  r'copy "C:\Flight Tools\Example User\" to "D:\Test Lab\Sample User\" --version']
        save_report(self.first, self.ship | {"ok": False, "errors": errors})
        self.assertEqual(json.loads(self.first.read_text())["errors"], [
            'file "<local>" was missing', "dir '<local>' was missing", "dir '<local>' was missing",
            'copy "<local>" to "<local>" --version'])


if __name__ == "__main__":
    unittest.main()
