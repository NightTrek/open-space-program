# Rigid vehicle solver performance at 120 Hz

**Pending human review.** This is a follow-up to [the flight solver measurements](solver-performance.md). It proposes implementation changes within [the six-axis model](rigid.md). Numbers below are observations on a shared machine. They add no timing gate, gameplay constraint or change to a saved record.

## What stays fixed

The range still solves at the selected physical frequency, 120 Hz in these trials. All original force samples, fuel changes and within-tick subdivisions remain. The calculation uses the same local axes, gravity reference, contact points and inertial coordinates. Propulsion, planetary conditions, the range clock and the rendering path are untouched.

- **Mass and inertia.** A bound assembly keeps one column of binary64 values for each fixed coordinate, dry mass and entry of the symmetric unit inertia tensor. The live part dictionaries remain authoritative for fuel. Each measurement records the current wet masses in a local array, reduces the centre of mass in the existing row order, then applies the parallel-axis theorem in that same order. Combining the dry components into a single moment would change the addition order. The independent reductions in the tests check this at several scales.
- **Angular momentum.** The three midpoint solves read the same inverse tensor. Quaternion multiplication and normalization now keep the intermediate scalars in binary64 locals. The update still rotates inertial momentum into the trial body frame, adds the half-step torque impulse and subtracts the mean wheel momentum before applying the inverse tensor. The final angular momentum update and the analytic coast policy remain in place.
- **Wheels and hull.** Each contact contributes the normal, lateral and longitudinal rows in discovery order. Each tangent reads the current normal multiplier at the same point. Spring compliance enters the effective inverse mass once for that step. All ten sequential passes still run unless the existing centred rigid contact solution applies. New rows and multipliers are local to the current solve. Forces, moments and impact measurements still come from the individual points.

The bound columns are rebuilt with the layout after configuration, restore and separation. They record fixed installation geometry. A future command that moves a part or changes its dry mass must rebuild that binding. Independent readers can share a stable layout because the intermediate masses belong to each call. A writer must still own its active craft. An editor measurement builds the columns directly from the supplied records and discards them after one query.

## Reproduction

Use the same standard Godot 4.7.2 executable and catalogue in each checkout. The baseline was `b458b19` and the solver revision was `292c2ed`. Those labels identify the original working copies. The commands below compare the integrated change with its parent and run the same benchmark in two clean directories. Use a checkout with the full history.

```sh
set -e
candidate=$(git log --diff-filter=A -1 --format=%H -- core/rigid/inertia.gd)
base="$candidate^"
out=$(mktemp -d)
export XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
mkdir "$out/base" "$out/candidate"
git archive "$candidate" project.godot core tools/bench_solver.gd | tar -xf - -C "$out/candidate"
git archive "$base" project.godot core | tar -xf - -C "$out/base"
git archive "$candidate" tools/bench_solver.gd | tar -xf - -C "$out/base"
cat > "$out/circuit.gd" <<'GD'
extends SceneTree
const Bench = preload("res://tools/bench_solver.gd")
const Pilot = preload("res://core/aeronautics/pilot.gd")


func _initialize() -> void:
	quit(0 if _circuit() else 1)


func _circuit() -> bool:
	var craft := Bench.specimen("swift")
	var pilot := Pilot.new()
	if not pilot.engage(craft, "circuit"):
		return false
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var events := []
	var observer := func(message: String, at: float): events.append([message, at])
	pilot.phase_changed.connect(observer)
	for second in 330:
		if not pilot.advance(craft, 1.0, observer):
			return false
		digest.update(var_to_bytes([craft.state, craft.snapshot(), craft.reason,
			pilot.snapshot(), pilot.view(craft), events]))
		events.clear()
		if second in [4, 64, 200, 318]:
			var data := pilot.snapshot()
			if not craft.restore(craft.snapshot()) or not pilot.restore(data, craft):
				return false
	print("TRACE circuit ", digest.finish().hex_encode(), " ", pilot.status, " ", craft.state.phase, " ", craft.state.elapsed_s)
	return craft.state.contact_count > 0
GD
python3 - "$out" <<'PY'
from pathlib import Path
import resource
import subprocess
import sys

root = Path(sys.argv[1])
def sample(side, *options, script="tools/bench_solver.gd"):
    before = resource.getrusage(resource.RUSAGE_CHILDREN)
    output = subprocess.check_output(
        ["nice", "-n", "12", "godot", "--headless", "-s", script, "--", *options],
        cwd=root / side, text=True)
    after = resource.getrusage(resource.RUSAGE_CHILDREN)
    cpu = after.ru_utime - before.ru_utime + after.ru_stime - before.ru_stime
    print(side, script, options, round(cpu, 4), "child CPU seconds", output)
    return output.splitlines()

for option in ["--trace", "--orbit"]:
    reference = sample("base", option)
    received = sample("candidate", option)
    if received != reference:
        raise SystemExit(f"Different records for {option}")
circuit = str(root / "circuit.gd")
if sample("base", script=circuit) != sample("candidate", script=circuit):
    raise SystemExit("Different records for the Swift circuit")
for side in ["base", "candidate", "candidate", "base"]:
    sample(side, "--thread-time", "3")
PY
python3 tools/check.py --suite solver_exact --phase-timeout 0
python3 tools/check.py --suite solver_performance --phase-timeout 0
```

The optional Linux scheduler clock measures time on the calling thread. The child CPU totals include startup, binding, the benchmark and shutdown. Neither measure includes a graphical display. Frequency changes, scheduler accounting and other work on the host can move the results in either direction.

## Evidence

### Numerical checks

The [exactness suite](../../tests/rigid/solver_exact.gd) compares independent ordered calculations for 1, 2, 7, 17 and 103 installed parts, off-axis moments, changing tank contents, wheel momentum and signed zero. It exercises a shared stable layout on two threads. The contact cases include one through four simultaneous feet, several time steps, lifting motion and changing brake demand. The suite compares the complete multiplier array and the final linear and angular velocities using the engine's binary encoding. The pre-change checkout lacked the shared inertia table and isolated iteration routine required by these tests. The new suite contains 129 checks.

The seven benchmark traces include partial ticks, readings, event arguments, a mid-run restore and a detached stage. The catalogue trace binds all 482 components in turn. The 500-second flight follows Spire's powered climb and orbital insertion to a periapsis of 149,971.984823 m and apoapsis of 150,007.848203 m. A separate 330-second Swift circuit starts from `Bench.specimen("swift")` with the aircraft pilot engaged in `circuit` mode. It advances one second at a time, restoring the aircraft and pilot after seconds 5, 65, 201 and 319. Each sample records the aircraft state, physical snapshot, reason, pilot snapshot, complete instrument view and the ordered phase and contact events, then clears the sampled events.

The reference and candidate streams matched byte for byte. The digests refer to this engine build, catalogue and scenario data. Re-run both copies with matching dependencies when any of those change.

| Stream | SHA-256 of the serialized samples |
| --- | --- |
| Catalogue | `2185ef4aba3a538a3c8061ec75245a50a1650a18976e6f11029f15006d6fb12e` |
| Spire flight | `f58f4623cdb6378bf9886c7c046dc7094c9e9bf98093d44cd1f203924d417f36` |
| Swift circuit | `258ebbd269586f23ef8f4ca4b8384e336985b7df7dcaea1a1cd66ae484ba9c7d` |

### Work per display interval

For a closer comparison under contention, a second trial loaded the baseline rigid scripts under a separate local resource path in the same process. It alternated which solver ran first. Each pair used fresh `Bench.specimen` instances, called the existing `Bench._sample` for 90 display intervals per instance, then compared the final state, snapshot and reason byte for byte outside the timed interval. Each active interval advances four physics ticks and refreshes the instruments. The coasting trial uses its own analytic interval.

The table reports median calling-thread microseconds per interval. The paired change is the median of each pair's relative change, so it can differ from the ratio of the two medians. Negative changes indicate less CPU time.

| Workload | Parts | Prior μs | Updated μs | Paired change | Pairs faster out of 12 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Spire from rest | 7 | 1,175.2 | 1,169.1 | +0.6% | 4 |
| Swift runway | 17 | 3,446.7 | 3,065.5 | −11.7% | 10 |
| Swift bank | 17 | 1,478.1 | 1,325.6 | −10.3% | 11 |
| Spent booster | 3 | 689.2 | 612.4 | −11.8% | 9 |
| Powered assembly with 96 extra cells | 103 | 3,113.6 | 2,920.2 | −13.2% | 11 |
| Instrumented Spire | 7 | 2,839.1 | 2,788.3 | −4.9% | 9 |
| 102-day analytic coast | 7 | 78.1 | 76.7 | −2.0% | 7 |

The five-call coast warmup could fall entirely inside one scheduler clock update. The coast timing used a separate 900-interval sample for each member of each pair. The longer batch changes only the length of the timing experiment. The ordinary trace retains the original coast interval and checkpoint sequence.

The largest reductions appeared during three-wheel contact and repeated measurements of a changing 103-part assembly. A straight Spire launch already takes the zero-torque shortcut. No reliable speed change was apparent there or on the analytic coast. Absolute timings varied under load, so these observations cannot predict a display frame rate.

### Assembly and replay

An intermediate version built another set of per-part objects for every editor query. On the seven-part vehicle this added about 11 μs to a one-shot measurement. Directly filling the columns from the supplied rows removed that overhead. In an eight-sample trial alternating the old and revised paths, median one-shot times were 69.7 and 43.1 μs for Spire, 157.1 and 74.8 μs for Swift, and 937.7 and 390.7 μs for the 103-part array. Binding a flying craft still incurs a one-time table construction cost. The table holds ten binary64 values and a link to the live record per part, with eight bytes of intermediate wet mass per part per call, plus container overhead.

A separate memory sample retained 64 layouts at once. The engine's static memory counter gave approximately 24.1 KB per Spire layout before and 24.4–24.9 KB after. The Swift layout changed from 66.6 KB to 64.1–65.1 KB. The 103-part layout changed from 316 KB to 293–305 KB. These figures cover the layout over an already bound vehicle. The live dictionary records were shared and excluded from both sides.

### Whole-process CPU time

Each standalone child included startup and shutdown. A single run of each trace and two runs per revision of the complete timing benchmark produced the following CPU seconds on a busy Linux host.

| Child workload | Prior seconds | Updated seconds |
| --- | ---: | ---: |
| Seven traces and catalogue | 5.05 | 5.19 |
| Guided Spire, 500 s | 8.86 | 6.57 |
| Pilot Swift, 330 s | 19.55 | 23.45 |
| Timing benchmark, three samples per case | 3.69, 5.28 | 4.70, 4.87 |

These results are mixed. Even the two baseline timings differed by 43%. The matched experiments support a reduction in work on specific trajectories. No consistent whole-process improvement was established under this load.

The slower standalone Swift run warranted a full paired replay. A second pilot and copy of its rigid solver ran in the same process, alternating the first mover after each one-second interval. Timing covered the pilot's advance including flight control. The comparison and extra checkpoint operations ran outside the timed interval. The two sets of 330 serialized samples matched at every second and produced the circuit digest above. The updated path used less calling-thread CPU in 254 of 330 intervals. The total measured time fell from 22.12 to 20.71 CPU seconds, a 6.4% reduction for this paired circuit.

The focused suites passed 1,770 checks across `solver_exact`, `solver_performance`, `rigid`, `pad_kinematics`, `anchored_air`, `drafting`, `load_paths` and `aeronautics`. The latter runs the complete [pilot circuit](../../tests/aeronautics/circuit.gd), including a partial-tick restore. Integration and rendered release checks are separate.
