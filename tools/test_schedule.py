"""Offline advisory scheduling checks. No engine, test history or display needed."""
from __future__ import annotations

import io
from itertools import product
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import check
import schedule
from suites import Registry, Shard


BUILD = "4.7.2.stable.official"
DURATIONS = {"short": 1, "zulu": 4, "alpha": 4, "start": 2, "resume": 7}


class Schedule(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.tests = self.root / "tests"
        (self.tests / "suites").mkdir(parents=True)
        for i, name in enumerate(("short", "zulu", "alpha", "trip")):
            phases = ["start", "resume"] if name == "trip" else [name]
            self.declare(name, phases, i)
        self.book = Registry.read(self.tests)
        self.source = self.save(self.report())

    def declare(self, name, phases, order):
        # Ties in cost must respect manifest execution order, even when
        # alphabetical order or the input report's key order differs.
        raw = {"suite": name, "script": name + ".gd", "order": order,
               "phases": [{"id": p, "checks": 1} for p in phases]}
        (self.tests / "suites" / (name + ".json")).write_text(json.dumps(raw))
        (self.tests / raw["script"]).touch()

    def report(self, durations=DURATIONS, *, suite=None, shard=None, rendered=False, book=None):
        book = book or self.book
        phases = book.select(suite, shard)
        data = {"ok": True, "errors": [], "registry": book.revision, "engine": BUILD,
                "rendered": rendered, "suite": suite or "all", "screenshots": {},
                "durations_s": {name: durations[name] for name in reversed(phases)},
                "phase_counts": dict.fromkeys(phases, 1),
                "cases": [{"id": name, "phase": name, "ok": True} for name in phases]}
        if shard:
            data["shard"] = shard.record()
        return data

    def save(self, data, name="report.json"):
        path = self.root / name
        path.write_text(json.dumps(data), encoding="utf-8")
        return path

    def test_exact_loads_and_ties(self):
        p = schedule.plan(self.book, [self.source], jobs=2)
        self.assertEqual(p["registry_s"], 13)
        self.assertEqual(p["longest_first_s"], 9)
        self.assertEqual(p["makespan_s"], 9)
        self.assertEqual(p["order"], "longest_first")
        self.assertEqual(p["timings_input"], 1)
        self.assertEqual([(r["suite"], r["worker"], r["start_s"], r["finish_s"]) for r in p["journeys"]],
                         [("trip", 1, 0, 9), ("zulu", 2, 0, 4), ("alpha", 2, 4, 8), ("short", 2, 8, 9)])
        self.assertTrue(p["advisory"])
        self.assertNotIn("ok", p)

    def test_recommend_registry_when_longest_first_loses(self):
        # Registry greedily reaches 6+6. Longest first gives 7+5.
        self.declare("last", ["last"], 5)
        book = Registry.read(self.tests)
        data = self.report(dict(zip(book.phases, [3, 2, 2, 1, 2, 2])), book=book)
        result = schedule.plan(book, [self.save(data)], jobs=2)
        self.assertEqual((result["registry_s"], result["longest_first_s"]), (6, 7))
        self.assertEqual(result["order"], "registry")
        self.assertEqual(result["makespan_s"], 6)
        self.assertEqual(schedule.runner_timings(result), {})
        self.assertIsNone(result["timings_input"])

    def test_scope_and_order_on_real_journeys(self):
        book = check.REGISTRY
        for jobs in (1, 2, 7, len(book.suites) + 1):
            for shard in (None, Shard(2, 5), Shard(9999, 9999)):
                with self.subTest(jobs=jobs, shard=shard):
                    p = schedule.plan(book, jobs=jobs, shard=shard)
                    expected = book.journeys(book.select(shard=shard))
                    seen = []
                    for row in p["journeys"]:
                        name = row["suite"]
                        names = [entry["id"] for entry in row["phases"]]
                        self.assertEqual(names, list(book.select(name)))
                        self.assertIn(name, expected)
                        self.assertTrue(1 <= row["worker"] <= jobs)
                        seen.extend(names)
                    self.assertCountEqual(seen, book.select(shard=shard).keys())
                    self.assertEqual(p["unused_workers"], max(0, jobs - len(expected)))

    def test_small_load_tables_against_independent_worker_scan(self):
        for values in product((1, 3), repeat=len(DURATIONS)):
            path = self.save(self.report(dict(zip(DURATIONS, values))))
            costs = {"short": values[0], "zulu": values[1], "alpha": values[2], "trip": sum(values[3:])}
            for jobs in (1, 2, 3, 5):
                with self.subTest(durations=values, jobs=jobs):
                    p = schedule.plan(self.book, [path], jobs=jobs)
                    expected = list(costs) if p["order"] == "registry" else sorted(costs, key=lambda n: -costs[n])
                    self.assertEqual([r["suite"] for r in p["journeys"]], expected)
                    clocks = [0] * jobs
                    for row in p["journeys"]:
                        start = min(clocks)
                        lane = clocks.index(start)
                        clocks[lane] += costs[row["suite"]]
                        self.assertEqual((row["worker"], row["start_s"], row["finish_s"]),
                                         (lane + 1, start, clocks[lane]))
                    self.assertEqual(p["makespan_s"], max(clocks))
                    self.assertEqual(p["makespan_s"], min(p["registry_s"], p["longest_first_s"]))

    def test_python_subset_does_not_suggest_an_unavailable_cli_selection(self):
        p = schedule.plan(self.book, [self.source], jobs=2, suites=("zulu", "alpha", "trip"))
        self.assertEqual(p["order"], "longest_first")
        self.assertIsNone(p["timings_input"])
        self.assertEqual(schedule.runner_timings(p), {"start": 2, "resume": 7, "zulu": 4, "alpha": 4})

    def test_select_whole_suites_only(self):
        p = schedule.plan(self.book, [self.source], jobs=1, suites=["trip", "short", "trip"])
        self.assertEqual([r["suite"] for r in p["journeys"]], ["short", "trip"])
        self.assertEqual(p["makespan_s"], 10)
        self.assertEqual(p["order"], "registry")
        for options in ({"suites": ["start"]}, {"suites": ["trip"], "shard": Shard(1, 2)},
                        {"jobs": 0}, {"jobs": True}):
            with self.subTest(options=options), self.assertRaises(ValueError):
                schedule.plan(self.book, **options)

    def test_cold_start(self):
        p = schedule.plan(self.book, jobs=10**9)
        self.assertEqual(p["order"], "registry")
        self.assertIsNone(p["makespan_s"])
        self.assertIsNone(p["longest_first_s"])
        self.assertIsNone(p["timings_input"])
        self.assertEqual(p["unused_workers"], 10**9 - 4)
        for row in p["journeys"]:
            self.assertEqual((row["basis"], row["samples"]), ("unknown", 0))
            self.assertIsNone(row["estimate_s"])
        self.assertEqual(schedule.plan(self.book, shard=Shard(9, 9))["journeys"], [])

    def test_partial_history_and_robust_aggregation(self):
        sources = [self.save(self.report(DURATIONS | {"resume": n}, suite="trip"), f"{n}.json")
                   for n in (7, 9, 100000)]
        p = schedule.plan(self.book, sources, jobs=2)
        rows = {r["suite"]: r for r in p["journeys"]}
        self.assertEqual(rows["trip"]["samples"], 3)
        self.assertEqual(rows["trip"]["estimate_s"], 11)
        self.assertEqual(rows["trip"]["observed_s"], [9, 100002])
        self.assertEqual(rows["zulu"]["estimate_s"], 5.5)
        self.assertEqual(rows["zulu"]["basis"], "imputed")
        self.assertEqual(rows["zulu"]["samples"], 0)
        self.assertIsNone(p["timings_input"])
        self.assertEqual(p["journeys"], schedule.plan(self.book, sources[::-1], jobs=2)["journeys"])

    def test_slow_phase_can_move_within_a_journey(self):
        # Each run took 102 seconds. Independent phase medians would
        # invent a three-second journey that never happened.
        phases = ("start", "resume", "dock")
        self.declare("trip", phases, 3)
        book = Registry.read(self.tests)
        sources = []
        for slow in phases:
            sample = dict.fromkeys(phases, 1) | {slow: 100}
            sources.append(self.save(self.report(sample, suite="trip", book=book), slow))
        forward = schedule.plan(book, sources, jobs=3)
        reverse = schedule.plan(book, sources[::-1], jobs=3)
        self.assertEqual(forward["journeys"], reverse["journeys"])
        real = next(r for r in forward["journeys"] if r["suite"] == "trip")
        self.assertEqual(real["observed_s"], [102, 102])
        self.assertEqual(real["estimate_s"], 102)

    def test_blended_timings_need_no_fake_report(self):
        one = self.save(self.report(dict(zip(DURATIONS, [1, 9, 2, 2, 2]))), "one")
        two = self.save(self.report(dict(zip(DURATIONS, [1, 1, 7, 3, 7]))), "two")
        p = schedule.plan(self.book, [one, two], jobs=2)
        self.assertEqual(p["makespan_s"], 9.5)
        self.assertIsNone(p["timings_input"])
        self.assertEqual(schedule.runner_timings(p), dict(zip(DURATIONS, [1, 5, 4.5, 2.5, 4.5])))

    def test_duplicate_input_does_not_skew_data(self):
        slow = self.save(self.report(DURATIONS | {"resume": 19}), "other")
        p = schedule.plan(self.book, [self.source, slow, slow])
        self.assertEqual(p["inputs"][2]["status"], "duplicate")
        self.assertEqual(p["journeys"][-1]["samples"], 2)
        self.assertEqual(p["journeys"][-1]["estimate_s"], 15)

    def test_invalid_engine_and_malformed_aggregate(self):
        for changed in ({"engine": " "}, {"shards": True}, {"shards": 0}):
            with self.subTest(field=changed):
                self.assertIsNone(schedule.plan(self.book, [self.save(self.report() | changed)])["makespan_s"])

    def test_shards_render_modes_and_engine(self):
        parts = [self.save(self.report(shard=Shard(i, 2)), f"part{i}.json") for i in (1, 2)]
        drawing = self.save(self.report(dict.fromkeys(DURATIONS, 8), rendered=True), "drawing.json")
        p = schedule.plan(self.book, [drawing, *parts], jobs=2)
        self.assertEqual(p["makespan_s"], 9)
        self.assertIsNone(p["timings_input"])
        self.assertEqual(schedule.runner_timings(p), DURATIONS)
        self.assertEqual(schedule.plan(self.book, [drawing, *parts], rendered=True)["makespan_s"], 40)
        other = self.save(self.report() | {"engine": BUILD + ".another"}, "other.json")
        with self.assertRaises(ValueError):
            schedule.plan(self.book, [*parts, other])
        keep = schedule.plan(self.book, [*parts, other], engine=BUILD)
        self.assertTrue(all(r["samples"] == 1 for r in keep["journeys"]))

    def test_older_registry_only_for_equal_whole_declarations(self):
        self.declare("new", ["new"], 7)
        self.declare("trip", ["start", "landing"], 3)
        book = Registry.read(self.tests)
        self.assertIsNone(schedule.plan(book, [self.source])["makespan_s"])
        current = self.save(self.report({"alpha": 11}, suite="alpha", book=book), "current.json")
        p = schedule.plan(book, [self.source, current], jobs=2, previous=self.book)
        rows = {r["suite"]: r for r in p["journeys"]}
        self.assertEqual(rows["alpha"]["basis"], "current")
        self.assertEqual(rows["alpha"]["estimate_s"], 11)
        self.assertEqual(rows["short"]["basis"], "previous")
        self.assertEqual(rows["short"]["estimate_s"], 1)
        self.assertEqual(rows["new"]["basis"], "imputed")
        self.assertEqual(rows["trip"]["basis"], "imputed")
        self.assertIsNone(p["timings_input"])
        focus = self.save(self.report(suite="short"))
        self.assertIsNone(schedule.plan(book, [focus], previous=self.book)["makespan_s"])

    def test_interrupted_or_malformed_never_counts(self):
        trial = self.report()
        corrupt = [{"errors": ["private"]}, {"ok": False}, {"ok": 1}, {"rendered": 0},
                   {"registry": "other"}, {"phase_counts": {}}, {"suite": "trip"}, {"engine": []},
                   {"cases": trial["cases"][:-1]}, {"cases": [{"ok": True, "phase": []}]},
                   {"shard": []}, {"shard": {"number": True, "total": 1}},
                   {"durations_s": {"start": 99}}, {"durations_s": DURATIONS | {"extra": 0}}]
        for value in (True, "private", None, [], {}, -1, 10**400, float("nan"), float("inf")):
            corrupt.append({"durations_s": DURATIONS | {"short": value}})
        corrupt.append({"durations_s": dict.fromkeys(DURATIONS, 1e308)})
        for i, change in enumerate(corrupt):
            with self.subTest(item=i):
                path = self.save(trial | change, "private.json")
                p = schedule.plan(self.book, [path, self.source], jobs=2)
                self.assertEqual(p["makespan_s"], 9)
                self.assertEqual(p["timings_input"], 2)
                self.assertNotIn("private", json.dumps(p))
                self.assertTrue(all(row["samples"] == 1 for row in p["journeys"]))

    def test_no_following_links_or_paths(self):
        with patch.object(Path, "is_symlink", return_value=True), \
                patch.object(Path, "read_text", side_effect=AssertionError("followed a link")):
            p = schedule.plan(self.book, [self.source])
        self.assertIsNone(p["makespan_s"])
        for blob in (b"[]", b"{", b'{"ok":true,"ok":true}', b"\xff", b"[" * 10000):
            self.source.write_bytes(blob)
            self.assertIsNone(schedule.plan(self.book, [self.source])["makespan_s"])

    def test_partial_run_cannot_lend_an_incomplete_chain(self):
        data = self.report(suite="trip")
        data["cases"].pop()
        del data["durations_s"]["resume"], data["phase_counts"]["resume"]
        p = schedule.plan(self.book, [self.save(data)], suites=["trip"])
        self.assertIsNone(p["makespan_s"])
        self.assertEqual(p["journeys_by_basis"], {"unknown": 1})
        self.assertEqual([x["id"] for x in p["journeys"][0]["phases"]], ["start", "resume"])

    def test_zero_seconds_are_known_and_a_tie_needs_no_hint(self):
        p = schedule.plan(self.book, [self.save(self.report(dict.fromkeys(DURATIONS, 0)))], jobs=4)
        self.assertEqual((p["registry_s"], p["longest_first_s"], p["makespan_s"]), (0, 0, 0))
        self.assertEqual((p["order"], p["timings_input"]), ("registry", None))
        self.assertTrue(all(r["basis"] == "current" for r in p["journeys"]))

    def test_past_minimum_or_script_change_invalidates_whole_journey(self):
        manifest = self.tests / "suites" / "trip.json"
        original = json.loads(manifest.read_text())
        for raw in (original | {"script": "replacement.gd"},
                    original | {"phases": [original["phases"][0], {"id": "resume", "checks": 2}]}):
            with self.subTest(script=raw["script"]):
                manifest.write_text(json.dumps(raw))
                p = schedule.plan(Registry.read(self.tests, must_exist=False), [self.source], previous=self.book)
                self.assertEqual(p["journeys_by_basis"], {"previous": 3, "imputed": 1})
                self.assertEqual(p["journeys"][-1]["basis"], "imputed")

    def test_report_payload_and_image_paths_never_escape(self):
        manifest = self.tests / "suites" / "trip.json"
        data = json.loads(manifest.read_text()) | {"screenshots": {"resume": "screen.png"}}
        manifest.write_text(json.dumps(data))
        book = Registry.read(self.tests)
        raw = self.report(book=book, rendered=True) | {"screenshots": {"resume": {"path": "private.png"}}}
        raw["cases"][0]["actual"] = "private content"
        path = self.save(raw, "private.json")
        with patch.object(Path, "read_bytes", side_effect=AssertionError("read an image")):
            p = schedule.plan(book, [path], rendered=True)
        self.assertEqual(p["makespan_s"], 18)
        self.assertNotIn("private", json.dumps(p))

    def test_nonfinite_total_from_separate_valid_samples(self):
        huge = dict.fromkeys(DURATIONS, 1e308)
        sources = [self.save(self.report(huge, suite=s), s) for s in ("alpha", "zulu")]
        with self.assertRaisesRegex(ValueError, "finite"):
            schedule.plan(self.book, sources)
        p = schedule.plan(self.book, sources, suites=["alpha"])
        self.assertEqual(p["makespan_s"], 1e308)

    def test_existing_runner_sees_complete_journeys(self):
        p = schedule.plan(self.book, [self.source], jobs=2)
        order = []

        def observe(phase, _minimum, _renderer, env, *_):
            order.append(phase)
            marker = Path(env["HOME"]) / "state"
            self.assertEqual(marker.exists(), phase == "resume")
            marker.touch()
            return {"seconds": 0.1}

        with patch.object(check, "REGISTRY", self.book), patch.object(check, "run_phase", observe), \
                patch.object(check, "ThreadPoolExecutor") as pool:
            pool.return_value.__enter__.return_value.map.side_effect = map
            hints = check.timing_hints(self.source, self.book.select(), BUILD, False)
            self.assertEqual(hints, schedule.runner_timings(p))
            done = check.execute(self.book.select(), ["--headless"], self.root, 2, None, timings=hints)
        self.assertEqual(order, ["start", "resume", "zulu", "alpha", "short"])
        self.assertEqual(list(done), list(self.book.phases))

    def test_cli_summary_does_not_write(self):
        before = set(self.root.iterdir())
        with patch.object(schedule.Registry, "read", return_value=self.book), \
                patch("sys.stdout", new_callable=io.StringIO) as out:
            self.assertEqual(schedule.main(["-j", "2", "--summary", str(self.source)]), 0)
        p = json.loads(out.getvalue())
        self.assertNotIn("journeys", p)
        self.assertEqual((p["journey_count"], p["phase_count"]), (4, 5))
        self.assertEqual(p["timings_input"], 1)
        self.assertEqual(set(self.root.iterdir()), before)


if __name__ == "__main__":
    unittest.main()
