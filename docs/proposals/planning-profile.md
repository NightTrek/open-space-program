# Workshop estimates for large assemblies

**Pending human review.** This is an implementation proposal for [YARD-03](../02-yard.md#yard-03--quantitative-review). It changes no design limits, saved fields, physical constants or test tolerances. The readings still describe ideal powered stages. Aerodynamic losses, runway contact and a time history belong to a real flight.

## Why this work is safe to omit in the workshop

The old estimate prepared a complete flight vehicle. That included points for wheel and hull contact, plus a scan of every other round part to find shielded faces. The stage projection never calls the aerodynamic or contact solver. Its force is a sum of the actual engine directions times the pressure-dependent thrust. Its moment is the sum of each nozzle arm about the wet centre of mass crossed with that engine’s force. Both use the original design transforms. The burn still uses the normal propulsion routines, including feed sharing, shortages, fuel debits and the first limiting resource.

- `Assembly.for_review` and `Assembly.bind` share validation, quaternion conversion, positions, basis vectors, local inertia, ancestry, fuel boundaries and final ascending part ID order. A review row has no contact or face fields. Flight always builds those fields and runs the original shielding pass.
- Each binding walks from a part to a resolved ancestor or the root. Unwinding the path records depth and the nearest closed release collar, falling back to the root. A missing parent or a cycle within a path is invalid. The private pool of a solid motor applies only after its children have inherited the actual feed boundary. This also handles parents supplied after their children.
- Ignition alone leaves the initial mass unchanged. A first-event release or any later stage gets a fresh ordered reduction. On the first cut the estimate indexes children by parent. It counts the union of simultaneous branches and skips parts already gone. Live flight still separates inner collars first and computes the physical impulses.

There is no shared mutable cache. A new review reads the whole current design. The parent walk and child index take linear work and temporary space. Ordering parts still requires sorting. Every reported stage still includes the full fuel breakdown. For a common pool of M motors and N tanks, the public result can itself require M × N tank references. The 1,027-part ring produced 5,230,300 serialized bytes per estimate. These costs remain relevant when a large design changes repeatedly.

## Verification

The [planning suite](../../tests/drafting/planning_exact.gd) compares full and compact bindings, checks atmospheric and vacuum estimates, and confirms that repeated inspection leaves the blueprint untouched. It covers an off-axis two-feed motor with a tilted nozzle, closed and crossfeed collars, a disabled solid between the motor and oxidizer, simultaneous and staggered nested cuts, and a leaf-first tower that drops 1,026 parts at its first event. A real Spire launch vehicle ignites and stages through the flight API to check the retained mass and detached count. Malformed graphs fail in both bindings. The low-level solver accepts signed whole stages, while the editor requires a nonnegative stage number. The tests preserve this existing distinction.

Before the cryogenic hardware and shared vacuum budget landed, the comparison used Godot 4.7.2 stable on Linux, baseline `fa98b27` and candidate `dc04071`. In isolated copies the SHA-256 digests of the same Godot `var_to_bytes` records matched across 2,068 samples.

| Compared records | Count |
| --- | ---: |
| Complete flight rows including contacts, face exposure, inertia, depth and feed identity | 498 |
| Full review results at 101,325 Pa, 22,500 Pa and vacuum | 1,494 |
| Initial, powered, restored, separated and staged flight snapshots | 76 |

The 498 fixtures used the 482 catalogue entries between a pod and motor plus four stock designs, two feed stacks, five rings and five towers. Fourteen complete vehicles also ran through ignition, three 0.375 s advances, save and restore, staging and another 0.02 s of flight. Each retained and released body was checked. The comparison covers these inputs on the same engine build. No cross-platform serialization guarantee is implied.

A second comparison used Godot random seed `20261226` and 80 shuffled attachment trees containing 2,169 installed parts. This compared all binding keys and values except the immutable catalogue objects, plus each complete estimate. The first run exposed a difference in the types of three dictionary keys. All seven flight-geometry fixtures reproduced it. Preserving literal String keys restored byte equality in all 160 comparisons. The focused suites passed 1,035 checks across `planning_exact`, `drafting`, `propulsion`, `solver_performance` and `rigid`.

## Measurements

The times below are medians of main-thread CPU time per complete `Review.inspect` on a shared host. They were recorded on `a353bea`. The follow-up key correction in `dc04071` affects only the full flight binding. The benchmark alternated old-first and new-first trials. The two medians can come from different pairs. The percentage is the median of the individual paired reductions. A single pod and the two stock vehicles used 600, 80 and 45 inspections per timed sample respectively. Each large sample measured one inspection. The last column gives retained binding data in bytes, measured separately in clean Godot processes.

| Fixture | Pairs | Before (ms) | After (ms) | Median reduction | Before → after (bytes) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Single pod | 8 | 0.161 | 0.153 | 8.0% | 4,000 → 3,520 |
| Spire, 7 parts | 8 | 2.13 | 1.51 | 34.5% | 25,688 → 22,328 |
| Swift, 17 parts | 8 | 2.09 | 1.68 | 19.7% | 61,128 → 53,400 |
| Shared fuel ring, 257 parts | 5 | 174.87 | 49.15 | 72.6% | 936,136 → 812,776 |
| Shared fuel ring, 1,027 parts | 3 | 3,185.64 | 232.53 | 92.2% | 3,740,464 → 3,247,504 |
| Ballast tower, 1,027 parts | 3 | 1,221.93 | 82.78 | 93.2% | 3,732,276 → 3,239,316 |
| Tower with first-event cut | 3 | 1,683.82 | 91.88 | 94.5% | 3,732,276 → 3,239,316 |

One sample each of the single pod and Spire ran slower. Machine load and scheduling vary, particularly for small cases. All 38 pairs matched byte for byte. A separate pair of clean Godot processes used 13.21 and 3.02 seconds of combined user and system CPU time. Each process warmed the catalogue, built each binding once, and measured the seven fixtures in table order with 800, 400, 200, 3, 1, 1 and 1 reviews respectively. Peak resident memory including the engine and all transient results was 113,628 and 112,660 KiB. These whole-process figures are single observations. They are distinct from the per-query times and retained memory above.

## Reproduction

Run `python3 tools/check.py --suite planning_exact --phase-timeout 0` for the deterministic checks. The following optional Linux measurement runs both revisions in one process with the same catalogue and runtime. It compares all result bytes before reporting the scheduled CPU time of the main thread. The measurements have no pass threshold. For a rebased integration use the corresponding before and after commits.

```sh
set -e
candidate=$(git log --diff-filter=A -1 --format=%H -- core/rigid/inertia.gd)
base="$candidate^"
out=$(mktemp -d)
export XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
git archive "$candidate" project.godot core tests/drafting/planning_cases.gd | tar -xf - -C "$out"
git show "$base:core/rigid/assembly.gd" > "$out/original_assembly.gd"
git show "$base:core/drafting/review.gd" |
  sed 's@res://core/rigid/assembly.gd@res://original_assembly.gd@' > "$out/original_review.gd"
cat > "$out/pairs.gd" <<'GD'
extends SceneTree
const Cases = preload("res://tests/drafting/planning_cases.gd")
const Original = preload("res://original_review.gd")
const Current = preload("res://core/drafting/review.gd")


func cpu():
	return FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ).get_line().get_slice(" ", 0).to_int()


func trial(engine, design, count):
	var result: Dictionary
	var t = cpu()
	for i in count:
		result = engine.inspect(design)
	return [cpu() - t, var_to_bytes(result)]


func _initialize():
	for row in [["single", 600, 8], ["spire", 80, 8], ["swift", 45, 8],
			["ring257", 1, 5], ["ring1027", 1, 3], ["stack", 1, 3], ["release", 1, 3]]:
		var label: String = row[0]
		var design: Dictionary
		match label:
			"single":
				design = Cases.radial(1)
				design.parts.resize(1)
			"ring257": design = Cases.radial(128)
			"ring1027": design = Cases.radial(513)
			"stack", "release": design = Cases.tower(1027, label == "release")
			_: design = Cases.example(label)
		for index in row[2]:
			var a = trial(Original if index % 2 == 0 else Current, design, row[1])
			var b = trial(Current if index % 2 == 0 else Original, design, row[1])
			var old = a if index % 2 == 0 else b
			var new = b if index % 2 == 0 else a
			if old[1] != new[1]:
				printerr("Changed estimate ", label)
				quit(1)
				return
			print("PAIR ", JSON.stringify([label, index, row[1], old[0], new[0], old[1].size()]))
	quit()
GD
nice -n 10 godot --headless --path "$out" -s pairs.gd
```

Each line gives the case, pair index, calls per sample, baseline nanoseconds, candidate nanoseconds and serialized byte count. The [fixture definitions](../../tests/drafting/planning_cases.gd) also work in either checkout separately. For retained binding memory, warm the catalogue once, construct the fixture, sample `OS.get_static_memory_usage()`, then immediately sample it again while holding the result of `Assembly.bind(Assembly.resolve(design, Catalog), Catalog)` or its `for_review` counterpart. The difference measures retained setup data and excludes the fixture and final report.

## Saved assemblies

The combined test also builds a sixfold ring from a saved three-part lower stage. It restores the
library into a fresh workshop, compares full and planning bindings, then fires the motors and
releases all six branches. The 18 released parts and four retained parts must account for the
original mass. This adds 15 checks to the focused test. It leaves the measured fixtures above
unchanged.

## Checking ownership after separation

The deck estimate and the vacuum budget now share the retained vessel's event schedule. The first combined run exposed a stale expectation in the planning fixture. It assumed the retained vehicle still had a stage 2 command for a motor on a detached branch. The simultaneous test expected an extra empty row and failed when indexing it. The nested test expected four rows.

The revised test follows the command on the physical vehicles. For simultaneous cuts the primary runs stages 0 and 1, dropping six parts together at the second step. In the nested example it runs 0, 1 and 3, dropping three parts at each release. In both cases the separated branch with parts 7, 8 and 9 owns stage 2. The test ignites its motor and compares the retained ship's serialized state byte for byte before and after the command. The primary's deck and vacuum projections must match the measured command ownership. The 153 checks also compare the vacuum budget across local pressure and gravity changes.
