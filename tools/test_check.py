"""Verification diagnostics and partial-run isolation."""
import json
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


if __name__ == "__main__":
    unittest.main()
