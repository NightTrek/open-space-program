# Flight geometry for saved assemblies

**Pending human review.** This implementation proposal covers [construction and release](../02-yard.md), following the [workshop estimates](planning-profile.md). It changes no hardware, forces, input limits, saved fields, timesteps or acceptance thresholds. No time in this report is a gate.

## What took the time

A workshop session copied the loaded Cask and Towline lower stage from Spire, installed copies around a separation collar and saved the resulting module. Another bench opened the module, requested a preview of every member, completed the placement on a pod and calculated its two stages. The range then rolled out the real flight, ignited the first stage, applied full throttle and advanced 3.75 ticks at 120 Hz. The trial read the complete fuel network, wrote and decoded an exact JSON checkpoint, restored the workshop, advanced another half tick, released the module and reopened a second checkpoint.

On the 1,026-part fixture, the initial measurement took 14 ms of scheduled CPU time to attach 512 tank and engine pairs. Committing the saved assembly on the second bench took 56 ms. The full estimate took 252 ms and a live fuel reading took 55 ms. Resolving the flight geometry alone took 3,961 ms. This work happened again at launch, on restore, and on both sides of a release. One release also searched the entire attachment list for the children of each part being removed.

## Flight geometry and separation

A round section has two axial drag fractions. For a receiving centre `p`, unit longitudinal axis `u` and candidate centre `q`, the existing calculation forms `d = q - p`, signed distance `s = d · u` and offset `d - u s`. The two axes must have absolute dot product at least 0.99999, the distance must be nonzero, and the squared offset must be at most 10⁻⁸ m². For each end, the original minimum of the unshielded area fractions still applies. These figures describe the existing calculation. The same shapes and tolerances apply.

- [Exposure](../../core/rigid/exposure.gd) collects only round sections. It sorts a temporary list on one coordinate, preferring a wide dimension across the stack. The externally visible records stay in part ID order. When there is only one possible mate, or when all centres share this coordinate, the exact tests run directly without sorting or searching.
- For each receiver, choose opposite corners of the centre bounds using the signs of its axis components. Their dot products bound the signed distance for all candidates. Project those extremes back onto the chosen coordinate, reversing them for a negative axis component. Two binary searches remove centres whose offset on that coordinate alone would exceed tolerance even at the nearest possible projection.
- The searches keep the same two vector subtractions and squared-length comparison as the full test. This preserves the rounding close to contact and at large coordinates. If a projected bound overflows, all centres remain candidates. Every retained pair gets the original test in the receiver's own direction. Opposite and slightly misaligned sections can expose different ends. Non-round wings and all original gear and hull contact points keep their normal processing.
- [Assembly.child_index](../../core/rigid/assembly.gd) records direct children in the original row order. A planning pass builds this index once on its first cut. A stage command with collars builds a fresh index once before the physical cuts. Ignition by itself needs none. Traversal skips subtrees already removed or scheduled. The plan counts the union of simultaneous cuts. The live solver still cuts deepest first, applies each original impulse and rebuilds both physical bodies after **each** separation.

Both indices are local to the operation. Sorting and searches cost O(n log n) for n round components plus the number of candidate pairs. Temporary storage is linear. A dense coaxial tower can still require every pair. A large number of cuts can also be expensive because each individual physical separation reconstructs the surviving body. A shared fuel pool still lists the reachable tanks for each motor. This proposal leaves that data and the burn calculation intact.

## Evidence

The [exposure suite](../../tests/rigid/exposure.gd) compares both faces directly to the complete pairwise scan for four stock designs, tolerance boundaries, mixed and reversed orientations, coincident centres, wings, and very large coordinates. It checks the bounds independently, exercises a tilted saved assembly, and compares predicted and actual cuts for six radial copies. Six collars give a wet mass of 138,880 kg. Six nested pairs give 139,060 kg. With no burn between stage commands the total remains unchanged, the retained pod is 700 kg, and each inner group is 23,030 kg. The nested layout additionally releases six 30 kg outer collars. Both layouts check fragment IDs, individual masses, physical state after restore and a second save.

A disposable instrumented copy recorded two calls to `child_index` per layout, even with 12 nested collars. The first call came from the estimate and the second from live separation. Rollout, ignition and restore recorded zero calls.

An early version of the six-way restore test compared dictionary insertion order in the editor draft. The baseline also rebuilds these keys in schema order on first restore and normalizes some StringName keys. The test compares exact serialized file text across this step, exact live body bytes and then exact internal snapshot bytes across a second restore.

The following observations used Godot 4.7.2 stable on a shared Linux host. The [measurement tool](../../tools/bench_assembly.gd) runs the same hardware through the pairwise baseline, then the indexed solver with a direct path for small stacks. The table compares baseline to the final run. Every case matched all nine SHA-256 signatures of Godot `var_to_bytes` records. Across the four designs this protects 36 comparisons covering draft geometry and estimates, full bindings except the immutable catalogue objects, launched and powered states, propellant readings, exact wire text, restored state, released bodies and the second restore.

| Parts and twist | Flight binding alone (ms) | Launch + restore + release + reopen (ms) | All measured workshop actions (ms) |
| --- | ---: | ---: | ---: |
| 10, 0 rad | 1.05 → below clock resolution | 18.94 → 15.45 | 41.63 → 31.94 |
| 258, 0 rad | 186.13 → 14.58 | 1,035.04 → 170.90 | 1,543.10 → 492.74 |
| 258, 0.21 rad | 121.19 → 31.02 | 912.84 → 427.61 | 1,325.61 → 964.66 |
| 1,026, 0 rad | 3,961.06 → 120.49 | 19,648.51 → 1,554.16 | 22,515.52 → 4,077.93 |

These are single observations of scheduled main-thread CPU time. The total excludes the separate diagnostic binding, the signature calculation, catalogue startup and setup between actions. Some short operations fall below the scheduler's update resolution. Another ten-part trial of the main change was slower, including unrelated steps such as encoding. Its total was 65.06 ms. No speedup is assumed for small vehicles. Godot's static memory counter recorded 3,736,812 bytes retained for the 1,026-part binding on both runs. This excludes temporary allocations released before the sample and does not measure peak memory.

A separate comparison alternated the original solver and the first indexed version in one process for ten pairs of samples after warming both. Each sample repeated the complete ten-part trial three times. Median CPU time for the four operations that bind geometry was 26.52 → 26.53 ms per trial. Median time across all measured actions was 58.19 → 60.09 ms. The candidate won two of ten comparisons for the four operations and four of ten for the whole trial. The runs varied substantially and the affected operations were slower in some cases. A second comparison isolated `Assembly.bind` from the rest of the workshop by preparing the input rows before each group of trials.

| Binding | Pairs | Repetitions per sample | Median before (ms) | Median after (ms) |
| --- | ---: | ---: | ---: | ---: |
| Single capsule | 8 | 300 | 0.046 | 0.049 |
| Capsule and motor | 8 | 160 | 0.115 | 0.128 |
| Spire | 8 | 45 | 0.404 | 0.326 |
| Swift | 8 | 45 | 1.104 | 1.132 |
| Dart | 8 | 45 | 0.370 | 0.358 |
| Courier | 8 | 45 | 0.456 | 0.412 |
| 32 collinear round sections | 6 | 2 | 9.519 | 2.869 |
| 128 collinear round sections | 6 | 2 | 87.062 | 18.840 |
| 129-part tilted ring | 6 | 2 | 62.077 | 12.858 |

The two-part case prompted the follow-up. A single possible mate needs just the exact test. An eight-pair comparison before and after that shortcut reduced median binding time from 0.122 to 0.106 ms with 160 repetitions per sample. The simpler version was faster in seven pairs. Skipping the search where all centres share one coordinate also avoids unnecessary work. The measurements for longer stacks varied in both directions.

For the 1,026-part vehicle in the final run, the 3.75-tick action took 706 ms of CPU time. A full live fuel query took 54 ms. JSON encoding and decoding took 341 ms and 539 ms. Constructing the body costs less, while this extreme vehicle remains too expensive to fly in real time.

Additional same-build comparisons matched 2,068 signatures across the 482 catalogue entries and 16 complete designs. Those signatures included 498 flight bindings, 1,494 reviews at three ambient conditions and 76 flight snapshots through power, restore and release. A separate set of 80 shuffled trees with 2,169 installed parts matched all 160 binding and review records using Godot random seed `20261226`. With seed `567898`, 180 tilted groups of 24 parts near the offset tolerance and at widely varying coordinate scales matched all 8,640 face values. Of these, 1,344 were partly or fully shielded. Every one of the 3,183 pairs excluded from 58,320 candidates failed the original offset test.

The seven standard flight traces and the catalogue trace from `godot --headless -s tools/bench_solver.gd -- --trace` matched the recorded reference streams of [the original solver measurements](rigid-profile.md). These include the Swift ground roll and bank, spent booster, powered array, instrumented climb, long coast and Spire staging. The direct streams include all eight fingerprints. The earlier report lists only the catalogue fingerprint and two separate long-flight examples.

Seven focused suites passed 1,389 checks on the final solver. The checks comprised `exposure` (125), `planning_exact` (97), `rigid` (238), `solver_performance` (397), `solver_exact` (129), `subassemblies` (317) and `flightline` (86). The context audit also passed. A run of the reproduction script with the four-pair case alone in clean archives matched all nine signatures.

## Reproduction

Run `python3 tools/check.py --suite exposure --phase-timeout 0` for the deterministic checks. For an integrated or rebased branch, use the corresponding baseline and candidate revisions with the same measurement files. The optional CLI takes a count of saved tank and engine pairs and an optional twist in radians. A bare invocation measures four pairs. Omit `--thread-time` for elapsed wall time. Each `TIME` line reports the case, operation, nanoseconds and net retained Godot bytes. Choose counts appropriate to local resources. Preparing a very large shared fuel network can use significant memory.


Use Bash in a checkout with the change history available.

```bash
set -eo pipefail
out=$(mktemp -d)
export XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
candidate=$(git log --diff-filter=A -1 --format=%H -- core/rigid/exposure.gd)
for version in before after
do
  revision="$candidate"
  if [ "$version" = before ]; then revision="$candidate^"; fi
  mkdir "$out/$version"
  git archive "$revision" project.godot core | tar -xf - -C "$out/$version"
  git archive "$candidate" tools/bench_assembly.gd tests/rigid/module_case.gd |
    tar -xf - -C "$out/$version"
  nice -n 10 godot --headless --path "$out/$version" -s tools/bench_assembly.gd \
    -- --thread-time 4 128 128/0.21 512 > "$out/$version.log"
  grep '^TRACE ' "$out/$version.log" > "$out/$version.trace"
  grep '^TIME ' "$out/$version.log"
done
diff -u "$out/before.trace" "$out/after.trace"
```

## Integration with engine budgets

On the combined branch, `Assembly.projected_cuts()` supplies a new reader to each call to the existing budget sequence. It builds the index lazily at the first cut. Each projection records previously emitted branches so nested collars contribute each part once. The live impulse solver has its own ordered cuts. The combined exposure checks include both simultaneous and nested motor assemblies. They compare two readings of the live vacuum projection to the workshop result, then follow the real physical release and checkpoint. The expanded suite contains 135 checks.
