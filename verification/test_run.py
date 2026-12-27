"""Independent checks for the optional cross-domain evidence runner."""
from contextlib import redirect_stderr, redirect_stdout
from copy import deepcopy
from decimal import Decimal
import io
import json
import math
import subprocess
from unittest.mock import patch
import unittest

import run
import solver

GODOT_BANNER = "Godot Engine v4.7.2.stable.official.ed1daf0bf"
Z3_BANNER = "Z3 4.13.3.0 C API"


class EvidenceTests(unittest.TestCase):
    def test_feasible_assumptions_and_no_counterexample(self):
        required = (("law", "sat", "unsat"), ("witness", "sat"))
        clean = "law\nsat\nunsat\nwitness\nsat\n"
        self.assertEqual(solver.check(clean, required), {"law": ["sat", "unsat"], "witness": ["sat"]})
        for broken in (clean.replace("law", "other"), clean.replace("unsat", "unknown"),
                       clean.replace("sat", "unsat", 1), clean.replace("unsat", "sat"),
                       clean[:-5], clean + "sat\n", clean + "(error bad)\n", ""):
            with self.assertRaises(ValueError):
                solver.check(broken, required)

    def test_negative_control_requires_the_expected_measurement(self):
        witness = "FAIL tie.used_kg: expected 0.78125 kg, observed 0.46875 kg, error 0.3125 kg > 7.11e-15 kg"
        def result(code, detail):
            return subprocess.CompletedProcess([], code, stdout="", stderr=detail + "\n")

        run.confirm_mutation(result(1, witness))
        for code, text in [(0, witness), (1, "other"), (-1, witness), (1, witness.replace("0.3125", "0.3124")),
                           (1, witness.replace("7.11e-15", "...")), (1, witness.replace("7.11e-15", "1")),
                           (1, "unrelated error\n" + witness), (1, witness.replace("tie.", "another."))]:
            with self.subTest(code=code, detail=text), self.assertRaises(ValueError):
                run.confirm_mutation(result(code, text))
        extra = result(1, witness)
        extra.stdout = "unexpected output"
        with self.assertRaises(ValueError):
            run.confirm_mutation(extra)

    def test_each_query_has_a_named_expectation(self):
        import re
        models = {p.relative_to(solver.ROOT).as_posix() for p in solver.ROOT.rglob("*.smt2")}
        self.assertEqual(set(solver.MODELS), models)
        for model, claims in solver.MODELS.items():
            raw = (solver.ROOT / model).read_text(encoding="utf-8")
            self.assertEqual(len({row[0] for row in claims}), len(claims), model)
            directives = re.findall(r'^\s*(\(echo "[^"]+"\)|\(check-sat\))', raw, re.MULTILINE)
            expected = []
            for label, *answers in claims:
                expected.append(f'(echo "{label}")')
                expected.extend(["(check-sat)"] * len(answers))
            self.assertEqual(directives, expected, model)

    def test_solver_errors_keep_unexpected_output_private(self):
        with self.assertRaises(ValueError) as caught:
            solver.check("law\nunknown\n/private", (("law", "unsat"),))
        self.assertNotIn("private", str(caught.exception))
        clean = "\n".join(item for row in solver.MODELS[solver.PROPELLANT] for item in row)
        with (patch("sys.argv", ["solver.py", "--json", "--z3", "z3"]),
              patch.object(subprocess, "check_output", side_effect=["Z3 version 4.13.3\n/private", clean]),
              redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()) as errors,
              self.assertRaises(SystemExit) as caught):
            solver.main([solver.PROPELLANT])
        self.assertEqual(caught.exception.code, 1)
        self.assertIn(solver.PROPELLANT, errors.getvalue())
        self.assertNotIn("private", errors.getvalue())

    def test_explicit_solver_selection_cannot_be_shadowed_or_empty(self):
        for flag in ("--z3", "--library"):
            for options in ([flag, ""], [flag, "private-input", flag + "=other-input"]):
                with self.subTest(options=options):
                    with (patch("sys.argv", ["solver.py", "--json", *options]),
                          patch.object(solver, "solve") as invoke, redirect_stderr(io.StringIO()) as errors,
                          redirect_stdout(io.StringIO()), self.assertRaises(SystemExit) as caught):
                        solver.main([solver.REVIEW])
                    self.assertEqual(caught.exception.code, 2)
                    self.assertNotIn("private-input", errors.getvalue())
                    invoke.assert_not_called()

    def test_api_parse_errors_cannot_exit_or_pass_as_proof(self):
        for code, output in [(4, b"sat"), (0, None), (0, b"sat")]:
            with self.subTest(code=code, output=output), patch.object(solver.ctypes, "CDLL") as open_api:
                api = open_api.return_value
                api.Z3_get_full_version.return_value = b"4.13.3.0"
                api.Z3_get_error_code.return_value = code
                context = api.Z3_mk_context.return_value

                def evaluate(active, source):
                    self.assertIs(active, context)
                    api.Z3_set_error_handler.assert_called_once_with(context, None)
                    return output

                api.Z3_eval_smtlib2_string.side_effect = evaluate
                if code or output is None:
                    with self.assertRaises(solver.SolverError):
                        solver.library("example", solver.ROOT / solver.REVIEW)
                else:
                    self.assertEqual(solver.library("example", solver.ROOT / solver.REVIEW),
                                     (Z3_BANNER, "sat"))
                api.Z3_del_context.assert_called_once_with(context)

    def test_embedded_nul_cannot_hide_a_later_obligation(self):
        for option in ("--z3", "--library"):
            with self.subTest(option=option):
                with (patch.object(solver.Path, "read_bytes", return_value=b"(check-sat)\0(check-sat)"),
                      patch.object(solver.ctypes, "CDLL") as api, patch.object(subprocess, "check_output") as cli,
                      patch("sys.argv", ["solver.py", option, "private-input"]), redirect_stderr(io.StringIO()) as err,
                      self.assertRaises(SystemExit) as caught):
                    solver.main([solver.REVIEW])
                self.assertEqual(caught.exception.code, 1)
                self.assertNotIn("private-input", err.getvalue())
                api.assert_not_called()
                cli.assert_not_called()

    def test_explicit_library_keeps_its_identity_and_errors_private(self):
        model = solver.REVIEW
        expected = solver.MODELS[model]
        replies = "\n".join(item for row in expected for item in row)
        with (patch("sys.argv", ["solver.py", "--library", "private-input", "--json"]),
              patch.object(solver, "library", return_value=(Z3_BANNER, replies)) as solve,
              patch.object(subprocess, "check_output") as cli, redirect_stdout(io.StringIO()) as out):
            solver.main([model])
        solve.assert_called_once_with("private-input", solver.ROOT / model)
        cli.assert_not_called()
        self.assertEqual(json.loads(out.getvalue())[model]["answers"], solver.check(replies, expected))
        self.assertNotIn("private-input", out.getvalue())
        with (patch("sys.argv", ["solver.py", "--library", "private-input", "--json"]),
              patch.object(solver, "library", side_effect=OSError("private-input")),
              redirect_stdout(io.StringIO()) as out, redirect_stderr(io.StringIO()) as errors,
              self.assertRaises(SystemExit) as caught):
            solver.main([model])
        self.assertEqual(caught.exception.code, 1)
        self.assertEqual(out.getvalue(), "")
        self.assertNotIn("private-input", errors.getvalue())

    def test_json_is_neither_a_proof_nor_automatically_valid_evidence(self):
        for report in ['{}', '[]', '{"status":"failed"}', '{"ok":false}', '{"count":null}',
                       '{"result":{"status":"failed"}}', '{"results":[{"ok":0}]}',
                       '{"count":2,"count":3}', '{"count":NaN}', '{"count":1e9999}']:
            result = subprocess.CompletedProcess([], 0, stdout=report, stderr="")
            with self.subTest(report=report), patch.object(run, "execute", return_value=result):
                with self.assertRaises(ValueError):
                    run.measurements("example")

    def test_every_registered_proof_and_witness_is_checked(self):
        valid = {name: {"solver": Z3_BANNER, "answers": {q: list(values) for q, *values in clauses}}
                 for name, clauses in solver.MODELS.items()}
        first = next(iter(valid))
        query = next(iter(valid[first]["answers"]))
        def test_program(report):
            result = subprocess.CompletedProcess([], 0, stdout=json.dumps(report), stderr="")
            with patch.object(run, "execute", return_value=result):
                return run.proofs()
        self.assertEqual(test_program(valid), valid)
        cli = {name: dict(row, solver="Z3 version 4.13.3 - 64 bit") for name, row in valid.items()}
        self.assertEqual(test_program(cli), cli)
        for broken in ({n: v for n, v in valid.items() if n != first},
                       dict(valid, other={"solver": "unused"}),
                       {**valid, first: dict(valid[first], status="failed")},
                       {**valid, first: dict(valid[first], solver="Z3 version 4.13.3 - 64 bit\n/private")},
                       {**valid, first: dict(valid[first], log="/private")},
                       {**valid, first: {"solver": Z3_BANNER, "answers": {}}},
                       {**valid, first: {"solver": "", "answers": valid[first]["answers"]}},
                       {**valid, first: {"solver": Z3_BANNER, "answers": {
                           **valid[first]["answers"], query: ["unknown"]}}}):
            with self.assertRaises(ValueError):
                test_program(broken)

    def test_partial_experiment_cannot_pass_as_a_complete_run(self):
        for script, report in [("staging/check.py", {"bounded": {"trees": 1}}),
                               ("propellant/check.py", {"godot": "engine"}),
                               ("claims/check.py", {"scope_matrix": {}}),
                               ("coast/check.py", {"godot": "engine"})]:
            result = subprocess.CompletedProcess([], 0, stdout=json.dumps(report), stderr="")
            with self.subTest(script=script), patch.object(run, "execute", return_value=result):
                with self.assertRaises(ValueError):
                    run.measurements(script)

    def test_unavailable_evidence_cannot_be_a_pass(self):
        good = lambda: {"measurements": 1}

        def broken():
            raise ValueError("private error")

        summary = run.assess({"first": good, "second": broken, "third": good})
        self.assertEqual(summary["status"], "failed")
        self.assertIn("third", summary["checks"])
        self.assertEqual(summary["checks"]["second"]["status"], "failed")
        self.assertNotIn("private error", str(summary))
        self.assertEqual(run.assess({"ok": good})["status"], "passed")


class TrialTests(unittest.TestCase):
    def measure(self, script, report):
        process = subprocess.CompletedProcess([], 0, stdout=json.dumps(report), stderr="")
        with patch.object(run, "execute", return_value=process):
            return run.measurements(script)

    def test_present_but_empty_groups(self):
        for script in ("claims/check.py", "coast/check.py", "staging/check.py", "propellant/check.py"):
            for value in (True, {"status": "failed"}):
                with self.subTest(script=script, value=value), self.assertRaises(ValueError):
                    self.measure(script, dict.fromkeys(run.EVIDENCE[script], value))

    def test_claims_require_the_known_overlap_and_full_board_replay(self):
        # Exercise the actual scheduler and SQLite adapter. Neither needs Godot.
        script = "claims/check.py"
        clean = run.measurements(script)
        api = clean["sqlite_api"]
        race = clean["broken_protocol"]
        for change in (dict(sqlite_api=dict(api, boards=1)), dict(sqlite_api=dict(api, lock_probes=True)),
                       dict(broken_protocol=dict(race, reason="unrelated")),
                       dict(broken_protocol=dict(race, trace=race["trace"][:-1])),
                       dict(scope_matrix={"names": 45}), dict(guarded_release={"valid_releases": 6})):
            with self.subTest(change=change), self.assertRaises(ValueError):
                self.measure(script, clean | change)
        # An eventual fix for an observation outside the claim must remain reportable.
        outside = clean["observations_outside_contract"]
        reuse = dict(outside["label_reuse"], delayed_release_cleared_reissue=False)
        updated = dict(clean, observations_outside_contract=dict(outside, label_reuse=reuse))
        self.assertEqual(self.measure(script, updated), updated)
        # An integrity error outside the contract remains visible without arbitrary SQL or local paths.
        warning = dict(statement="UPDATE OR ABORT claims SET data=data", error="/private")
        observed = dict(outside, legacy_write_errors=[warning])
        report = dict(clean, observations_outside_contract=observed)
        summary = self.measure(script, report)
        self.assertIn("SQLite integrity error", json.dumps(summary))
        self.assertNotIn("private", json.dumps(summary))
        warning["statement"] = "private SQL"
        with self.assertRaises(ValueError):
            self.measure(script, report)

    def coast_report(self):
        witness = "circle.quarter.velocity_y expected -2048 m/s, observed 2048 m/s, absolute error 4096 m/s"
        errors = dict(position_m=0.0, velocity_mps=0.0, energy_j_kg=0.0, angular_m2_s=0.0)
        peaks = dict(craft=dict(errors, readout_j_kg=0.0), map=errors, reference=errors)
        trial = dict(energy_j_kg=0.0, angular_m2_s=[0.0] * 3, max_abs=peaks)
        edge = dict(trial, exceedances=0, eccentricity=0.99,
                    peak_at={kind: dict.fromkeys(peaks[kind], 1) for kind in ("craft", "map")})
        edges = dict.fromkeys(("just_below", "just_above", "below_12", "below_10"), edge)
        study = dict(enforced=False, ticks=run.EDGE_TICKS, trials=edges)
        trials = {name: dict(trial, ticks=ticks) for name, ticks in run.COAST_TICKS.items()}
        return dict(godot=GODOT_BANNER, hz=120, scale_fraction=2**-41, reference_fraction=2**-64,
                    circle=dict(quarter=errors, full=errors), negative_control=witness,
                    kick_drift_kick=dict(energy_change_j_kg=0.0162, witness_error=errors),
                    trials=trials, edge_study=study)

    def test_signed_velocity_and_coast_coverage(self):
        script = "coast/check.py"
        clean = self.coast_report()
        errors, witness = clean["circle"]["quarter"], clean["negative_control"]
        trials, study = clean["trials"], clean["edge_study"]
        edges = study["trials"]
        edge = edges["below_12"]
        peaks = edge["max_abs"]
        self.assertEqual(self.measure(script, clean), clean)
        for change in (dict(negative_control=witness.replace("4096", "4097")),
                       dict(edge_study=dict(study, trials=dict(edges, below_12=dict(edge, eccentricity=True)))),
                       dict(trials={k: v for k, v in trials.items() if k != "radial"}),
                       dict(trials=dict(trials, circle=dict(trials["circle"], ticks=[1]))),
                       dict(trials=dict(trials, circle=dict(trials["circle"], max_abs={"map": errors}))),
                       dict(circle={"quarter": errors}), dict(edge_study=dict(study, ticks=[True])),
                       dict(edge_study=dict(study, trials=dict(edges, below_12=dict(edge, exceedances=1))))):
            with self.assertRaises(ValueError):
                self.measure(script, clean | change)
        first = dict(field="below_12.tick1.craft.position_m", error=0.1, limit=0.05)
        diagnostic = dict(edge, exceedances=1, first=first,
                          max_abs=dict(peaks, craft=dict(peaks["craft"], position_m=0.1)))
        measured = dict(clean, edge_study=dict(study, trials=dict(edges, below_12=diagnostic)))
        self.assertEqual(self.measure(script, measured), measured)
        for change in (dict(field="below_12.tick3.map.unknown"), dict(error=0.2), dict(limit=0.4)):
            diagnostic["first"] = first | change
            with self.subTest(change=change), self.assertRaises(ValueError):
                self.measure(script, measured)

    def test_every_finite_step_error_uses_the_existing_budget(self):
        report = self.coast_report()
        step = report["kick_drift_kick"]
        for field in run.METRICS:
            step["witness_error"] = dict.fromkeys(run.METRICS, 2**-41)
            self.assertEqual(self.measure("coast/check.py", report), report)
            step["witness_error"][field] = 1000.0
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.measure("coast/check.py", report)

    def test_last_measurement_can_only_be_one_exceedance_even_if_rounded(self):
        report = self.coast_report()
        trial = deepcopy(report["edge_study"]["trials"]["below_12"])
        report["edge_study"]["trials"]["below_12"] = trial
        trial["max_abs"]["map"] = dict(trial["max_abs"]["map"], angular_m2_s=1.0)
        trial["peak_at"]["map"]["angular_m2_s"] = run.EDGE_TICKS[-1]
        first = dict(field="below_12.tick1057536000.map.angular_m2_s", error=1.0, limit=0.1)
        for count in (2, 270):
            trial.update(exceedances=count, first=first)
            with self.subTest(count=count), self.assertRaises(ValueError):
                self.measure("coast/check.py", report)
        # The adapter compares high-precision errors before encoding both values as floats.
        error, limit = Decimal("1.00000000000000000001"), Decimal(1)
        self.assertGreater(error, limit)
        trial.update(exceedances=1, first=dict(first, error=float(error), limit=float(limit)))
        self.assertEqual(self.measure("coast/check.py", report), report)

    def test_unexpected_details_cannot_reach_the_summary(self):
        clean = self.coast_report()
        for change in (dict(godot="Warning in /private"), dict(godot=GODOT_BANNER + " - /private"),
                       dict(log="/private"), dict(trials=dict(clean["trials"], other="/private")),
                       dict(circle=dict(clean["circle"], log="/private")),
                       dict(circle=dict(clean["circle"], quarter=dict(clean["circle"]["quarter"], log="/private")))):
            report = clean | change
            summary = run.assess({"coast": lambda report=report: self.measure("coast/check.py", report)})
            with self.subTest(change=next(iter(change))):
                self.assertEqual(summary["status"], "failed")
                self.assertNotIn("private", json.dumps(summary))

    def test_propellant_coverage_and_peak_errors(self):
        clean = dict(godot=GODOT_BANNER + " - https://godotengine.org", intervals=1492, flights=15,
                     interval_max_error={"kg": 0.0, "s": 0.0, "kg/s": 0.0},
                     flight_max_error={"kg": 0.0, "s": 0.0})
        script = "propellant/check.py"
        self.assertEqual(self.measure(script, clean), clean)
        for change in (dict(godot="   "), dict(intervals=1491), dict(flights=True), dict(flights=-1),
                       dict(interval_max_error=clean["flight_max_error"]), dict(flight_max_error=["kg"])):
            with self.subTest(change=change), self.assertRaises(ValueError):
                self.measure(script, clean | change)
        for bad in (False, None, "0", -1, float("inf"), float("nan")):
            with self.subTest(peak=bad), self.assertRaises(ValueError):
                self.measure(script, dict(clean, flight_max_error={"kg": bad, "s": 0.0}))

    def test_no_peak_can_exceed_every_tolerance_in_its_fixture(self):
        # The independently worked maxima come from the rational interval
        # fixture, the heaviest seven-part flight and the analytic circle.
        interval = {"kg": 1.875, "s": 1 / 32, "kg/s": 98}
        flight = {"kg": 5203.4, "s": 0.5}
        values = dict(godot=GODOT_BANNER, intervals=1492, flights=15,
                      interval_max_error=dict.fromkeys(interval, 0), flight_max_error=dict.fromkeys(flight, 0))
        for field, scales in (("interval_max_error", interval), ("flight_max_error", flight)):
            for unit, maximum in scales.items():
                with self.subTest(field=field, unit=unit):
                    report = deepcopy(values)
                    limit = 64 * math.ulp(maximum)
                    report[field][unit] = limit
                    self.assertEqual(self.measure("propellant/check.py", report), report)
                    report[field][unit] = math.nextafter(limit, math.inf)
                    with self.assertRaises(ValueError):
                        self.measure("propellant/check.py", report)

        for arc in ("quarter", "full"):
            for unit, magnitude in (("position_m", 2**20), ("velocity_mps", 2**11),
                                    ("energy_j_kg", 2**22), ("angular_m2_s", 2**31)):
                with self.subTest(arc=arc, unit=unit):
                    report = self.coast_report()
                    readings = report["circle"][arc] = report["circle"][arc].copy()
                    readings[unit] = magnitude * 2**-41
                    self.assertEqual(self.measure("coast/check.py", report), report)
                    readings[unit] = math.nextafter(readings[unit], math.inf)
                    with self.assertRaises(ValueError):
                        self.measure("coast/check.py", report)

    def test_staging_controls_require_both_right_failures_and_an_unchanged_range(self):
        drop = dict(part=5, copies=0, onboard_kg=750.0, rejected=True, unchanged=True)
        copy = dict(part=4, copies=2, onboard_kg=1425.0, rejected=True, unchanged=True)
        traces = {
            "five": dict(owners=[["1"], ["4", "5"], ["2", "3"]], tick=0, partial_tick=0.0, onboard_kg=1425.0),
            "siblings": dict(owners=[["54", "77", "88"], ["30", "40"], ["96", "9007199254740992"],
                                     ["19", "9007199254740993"]], tick=0, partial_tick=0.0, onboard_kg=1800.0),
            "powered": dict(owners=[["1", "2"], ["3", "4"], ["5", "6"]],
                            tick=63, partial_tick=0.75, onboard_kg=1787.0),
        }
        clean = dict(godot=GODOT_BANNER, traces=traces, controls=dict(drop=drop, copy=copy),
                     bounded=dict(through=6, trees=8477, cut_sets=259385, releases=642886))
        script = "staging/check.py"
        self.assertEqual(self.measure(script, clean), clean)
        for name, changes in (("drop", [dict(part=4), dict(copies=False), dict(rejected=1)]),
                              ("copy", [dict(unchanged=False), dict(copies=1), dict(onboard_kg=750.0)])):
            for change in changes:
                controls = clean["controls"].copy()
                controls[name] = controls[name] | change
                with self.subTest(control=name, change=change), self.assertRaises(ValueError):
                    self.measure(script, dict(clean, controls=controls))
        for change in (dict(controls={"drop": drop}), dict(traces={"five": traces["five"]}),
                       dict(bounded=dict(clean["bounded"], trees=1)),
                       dict(traces=dict(traces, powered=dict(traces["powered"], owners=[])))):
            with self.assertRaises(ValueError):
                self.measure(script, clean | change)


class CommandTests(unittest.TestCase):
    def invoke(self, *args):
        with redirect_stdout(io.StringIO()) as output:
            code = run.main(list(args))
        return code, output.getvalue()

    def test_list_and_bad_selection_do_not_run_any_process(self):
        with patch.object(run, "execute") as execute:
            code, listing = self.invoke("--list")
            self.assertEqual(code, 0)
            scripts = {word for word in listing.split() if word.endswith("/check.py")}
            local = {path.relative_to(run.ROOT.parent).as_posix() for path in run.ROOT.rglob("check.py")}
            self.assertEqual(scripts, local)
            for command in ("claims/test_claims.py", "--mutant", "solver.py"):
                self.assertIn(command, listing)
            self.assertEqual(self.invoke("--list", "--all", "--prove"), (0, listing))
            self.assertNotIn("solver.py", self.invoke("--list", "--all")[1])
            for flags in (("--only", "../anything.py"), ("--all", "--only", "claims")):
                with redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as caught:
                    self.invoke(*flags)
                self.assertEqual(caught.exception.code, 2)
            execute.assert_not_called()

    def test_default_checks_optional_replays_and_solver_stay_separate(self):
        defaults = ["claims", "coast", "staging", "propellant", "meter_mutation",
                    "authority", "inertia", "wheels"]
        extra = ["berthing", "editor_history", "review", "thermal_balance"]
        for flags, groups in (([], defaults), (["--all"], defaults + extra)):
            for prove in (False, True):
                args = flags + (["--prove"] if prove else [])
                with self.subTest(args=args), patch.object(run, "execute", side_effect=OSError("private")):
                    code, output = self.invoke(*args)
                    self.assertEqual(code, 1)
                    self.assertNotIn("private", output)
                    report = json.loads(output)
                    self.assertEqual(report["solver_requested"], prove)
                    self.assertEqual(list(report["checks"]), groups + (["solver"] if prove else []))
        for name in ["authority", "inertia", "wheels", *extra]:
            with self.subTest(name=name), patch.object(run, "execute", side_effect=OSError("private")):
                code, output = self.invoke("--only", name)
                self.assertEqual(code, 1)
                self.assertNotIn("private", output)
                self.assertEqual(list(json.loads(output)["checks"]), [name])
                self.assertIn(f"verification/{name}/check.py", output)

    def check_flight(self, name, clean, controls, valid=True):
        outputs = [subprocess.CompletedProcess([], 0, clean, "")]
        outputs.extend(subprocess.CompletedProcess([], *result) for result in controls)
        with patch.object(run, "execute", side_effect=outputs) as execute:
            code, output = self.invoke("--only", name)
        self.assertNotIn("/private", output)
        self.assertEqual(code, 0 if valid else 1, output)
        result = json.loads(output)["checks"][name]
        if valid:
            calls = ["python3 -B verification/" + " ".join(call.args) for call in execute.call_args_list]
            self.assertEqual(calls, run.commands(name))
            return result["evidence"]
        self.assertEqual(result["status"], "failed")

    def test_authority_model_all_routes_and_rejection_control(self):
        clean = (f"Model: 17 states, 108 transitions, 28 rejected, depth 4\n{GODOT_BANNER}\n\n"
                 "PASS powered 12\nPASS burn 4\nPASS runway 4\nPASS separated 8\nPASS docking 11\n")
        witness = "FAIL powered / pitch=2: rejection changed owner ascent to manual\n"
        fault = (1, witness, "")
        self.assertEqual(self.check_flight("authority", clean, [fault])["observations"]["docking"], 11)
        for bad in (clean.replace("108", "18"), clean.replace("burn", "runway"),
                    clean.replace("docking 11", "docking 10"), clean.replace(GODOT_BANNER, "/private")):
            self.check_flight("authority", bad, [fault], False)
        for other in ((0, witness, ""), (1, "FAIL /private", ""), (1, witness, "/private")):
            self.check_flight("authority", clean, [other], False)

    def test_inertia_requires_all_readings_and_the_missing_parallel_axis_term(self):
        clean = ("asymmetric pad | kg 18745.0 | center m [1.0424779941317683, -2.6793144838623633, -0.7405974926647105]\n"
                 "I xx yy zz xy xz yz kg m^2 [121693.47768587468, 50753.26733174472, 109300.72128941507, "
                 "17145.06448060348, 10652.900004141115, -9039.971091771251]\n"
                 "PASS 8 bench, 8 launch, 9 powered/separated/restored body readings\n")
        witness = ("FAIL asymmetric.bench.Ixx expected 64669.15388824562, observed 121693.47768587468, "
                   "tolerance 1.86e-09\n")
        fault = (1, "", witness)
        self.assertEqual(self.check_flight("inertia", clean, [fault])["mass_kg"], 18745)
        for bad in (clean.replace("8 launch", "7 launch"), clean.replace("1.0424779941317683", "true"),
                    clean.replace("-9039.971091771251", "1e999"), clean.replace("18745", "18744")):
            self.check_flight("inertia", bad, [fault], False)
        for bad in (witness.replace("64669", "64670"), witness.replace("Ixx", "Ixy"),
                    witness.replace("121693", "121692"), witness + "/private", "FAIL unavailable"):
            self.check_flight("inertia", clean, [(1, "", bad)], False)

    def test_wheels_requires_all_rates_and_distinct_sign_controls(self):
        clean = GODOT_BANNER + "\n"
        for name in ("free", "jets", "disabled"):
            for tick, rotor in enumerate(("48", "47.7734375", "47.7734375"), 1):
                external = "2.96875" if name == "jets" else "0"
                if name == "disabled":
                    rotor = "0"
                clean += (f"{name}.tick{tick} rotor x {rotor}, external {external}, "
                          "balance error 0, endpoint minus external 0 N m s\n")
        clean += ("oblique rotor (47.9998333028247, -0.11314734125437238, 0.05657367062718619), "
                  "balance error 2.57e-14 N m s\nsplit balance error 0, worst following tick 0 N m s\n"
                  "mixed 64 Hz, peak component per tick 0, endpoint L1 drift 0 N m s\n"
                  "mixed 128 Hz, peak component per tick 0, endpoint L1 drift 0 N m s\n"
                  "pose 64/128 Hz gap 9.5e-07 rad\n"
                  "mixed 256 Hz, peak component per tick 0, endpoint L1 drift 0 N m s\n"
                  "pose 128/256 Hz gap 2.4e-07 rad\nPASS wheels\n")
        reaction = (1, GODOT_BANNER, "FAIL free.tick1.balance_nms expected (47.88671875, 0.0, 0.0), "
                    "observed (48.11328125, 0.0, 0.0), error 0.2265625, bound 1.91545e-13")
        drive = (1, GODOT_BANNER, "FAIL free.tick1.rotor_nms expected (48.0, 0.0, 0.0), "
                 "observed (47.66015625, 0.0, 0.0), error 0.33984375, bound 0")
        pair = [reaction, drive]
        self.assertEqual(set(self.check_flight("wheels", clean, pair)["controls"]), {"reaction", "drive"})
        for bad in (clean.replace("mixed 256", "mixed 128"), clean.replace("48,", "47,", 1),
                    clean.replace("gap 9.5e-07", "gap 1e999"), clean.replace("PASS wheels", ""),
                    clean.replace("split balance error 0", "split balance error -1")):
            self.check_flight("wheels", bad, pair, False)
        for other in ([drive, reaction], [reaction, reaction], [reaction, (1, GODOT_BANNER, "/private")],
                      [reaction, (2, *drive[1:])], [(1, "/private", reaction[2]), drive]):
            self.check_flight("wheels", clean, other, False)

    def test_selected_checks_continue_with_safe_local_diagnostics(self):
        invalid = subprocess.CompletedProcess([], 0, stdout='{"godot":"private log"}', stderr="")
        missing = subprocess.CompletedProcess([], 2, stdout="private data", stderr="private path")
        with patch.object(run, "execute", side_effect=[invalid, missing]) as execute:
            code, output = self.invoke("--only", "propellant", "--only", "propellant", "--prove")
        self.assertEqual([c.args[0] for c in execute.call_args_list], ["propellant/check.py", "solver.py"])
        self.assertEqual(code, 1)
        self.assertNotIn("private", output)
        report = json.loads(output)
        self.assertTrue(report["solver_requested"])
        self.assertEqual(list(report["checks"]), ["propellant", "solver"])
        self.assertIn("verification/propellant/check.py", output)
        self.assertIn("verification/solver.py", output)
        self.assertEqual(report["checks"]["solver"]["exit_code"], 2)
        self.assertEqual(report["checks"]["propellant"]["field"], "intervals")

    def test_explicit_solver_or_meter_selection_runs_only_that_check(self):
        for name, wants_solver in (("meter_mutation", False), ("solver", True)):
            with self.subTest(name=name), patch.object(run, "execute", side_effect=OSError("private")) as execute:
                code, output = self.invoke("--only", name)
                self.assertEqual(code, 1)
                self.assertNotIn("private", output)
                report = json.loads(output)
                self.assertEqual(report["solver_requested"], wants_solver)
                self.assertEqual(list(report["checks"]), [name])
                execute.assert_called_once()


if __name__ == "__main__":
    unittest.main()
