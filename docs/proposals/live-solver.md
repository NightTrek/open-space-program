# Contact and multi-engine costs during flight

**Pending human review.** This follow-up to the [assembly measurements](assembly-exposure.md) covers continuous motion under the [six-axis model](rigid.md). It proposes two changes to temporary solver data. The observations introduce no vehicle limits, timing gates, force changes or new save fields.

## Where the time went

The [flight fixture](../../tests/rigid/live_case.gd) saves the Cask and Towline lower stage from Spire, places copies around a separation collar and mounts the resulting module below a pod. With 512 pairs, 2,048 support points touched the pad during the first four ticks. That meant 6,144 constrained directions per pass. On the first tick all 6,144 multipliers changed in each of the ten passes. The many contacts represented real work even when the vehicle appeared stationary.

A separate 256-point probe spent 5.63 ms constructing the old constraint objects and another 5.69 ms iterating them. Iterating prepacked rows took 4.42 ms. The new path builds those rows directly to avoid paying both construction and conversion costs. Once airborne, the launcher's repeated engines still requested the same model rating at the same air conditions many times in one demand calculation.

## Solver invariants

- [Contact](../../core/rigid/contact.gd) creates one [set of rows](../../core/rigid/contact_rows.gd) at the first touching point of each physical step. Discovery order still determines the solve order. Each point contributes a normal, a lateral tangent and a longitudinal tangent. The current normal support bounds both friction impulses on that same pass. The simultaneous centred solution, support seed, ten sequential passes, suspension half-kick and clearance correction are unchanged. Load traces retain the original normal, longitudinal, lateral order of addition and 64-bit part IDs.
- The lever arm for a unit direction `n` at centre-relative point `r` remains `r × n`. The symmetric inverse tensor acts on that arm in binary64 before the resulting angular rate is converted to the engine's vector precision. Translational deltas, directions and arms remain vectors. Inverse effective mass, spring compliance and accumulated impulse remain binary64. No impulses carry over to another step.
- The [bound layout](../../core/rigid/layout.gd) records whether enabled motors repeat a model, rebuilding that information during configuration, restore and separation. For a repeated built-in model, [the body](../../core/rigid/body.gd) reuses the rating only within one [demand](../../core/rigid/propulsion.gd) call. Each motor receives an independent dictionary of scalar ratings. Custom libraries still get every callback in order. Fuel availability, mixture, spool, throttle, gimbal, force and moment remain per installation.
- This reuse depends on immutable catalogue definitions and a common pressure, density, Mach number and full rated setting for every lookup in a sample. If a future model measures inlet conditions separately or varies that rated setting, include those inputs in the key or remove the reuse. There is no cross-vehicle or cross-tick cache.

## Measurements

Godot 4.7.2 stable ran headless on a shared Linux host. Each interval advances four ticks at 120 Hz and includes live commands and the resulting instrument readings. Numeric fixtures have two parts per pair plus the pod and collar. Airborne and vacuum trials start at 15 km and 200 km altitude with nonzero linear and angular velocity. Air, vacuum and staged trials vary pitch on each interval and include yaw and roll. The staged trial advances both pieces after separation. An idle craft rests on the contacts without ignition. A parked craft uses the existing explicit restraint.

For the matched trials, two copies of the rigid scripts shared the same catalogue, vehicle design and conditions in one process. Both restored the same snapshot and accumulated 0.375 of a tick before the first timed interval. They alternated which solver advanced first on each interval and each repeat. At interval index `floor(count / 2)`, both solvers resumed from a fresh checkpoint. The timings measure scheduled CPU time of the calling thread. They exclude setup, that extra checkpoint, the separation command and comparisons. Each timing column is the median of the per-trial means. Savings are the median of the paired relative differences. These statistics need not give the same ratio.

| Vehicle and condition | Intervals per trial | Prior ms | Revised ms | Paired savings | Faster trials |
| --- | ---: | ---: | ---: | ---: | ---: |
| Spire, 7 parts, launch | 24 | 1.249 | 1.169 | 4.9% | 5/6 |
| Swift, 17 parts, runway | 18 | 2.257 | 1.865 | 21.6% | 5/6 |
| 34 parts, idle | 3 | 10.011 | 4.799 | 53.6% | 6/6 |
| 34 parts, launch | 6 | 14.369 | 8.339 | 41.7% | 6/6 |
| 130 parts, launch | 4 | 72.832 | 32.824 | 50.9% | 6/6 |
| 130 parts, air | 6 | 17.169 | 15.174 | 14.9% | 5/6 |
| 130 parts, vacuum | 6 | 15.038 | 13.329 | 10.5% | 6/6 |
| 130 parts, motors cut | 8 | 3.910 | 3.952 | 1.8% | 4/6 |
| 130 parts, stage | 4 | 15.331 | 14.442 | 5.6% | 5/6 |
| 130 parts, parked | 24 | 0.362 | 0.357 | −0.2% | 3/6 |
| 1,026 parts, launch | 1 | 710.272 | 323.569 | 55.6% | 4/4 |
| 1,026 parts, air | 2 | 126.607 | 114.996 | 11.6% | 4/4 |

The strongest result is the lower cost of many simultaneous contacts. Cut and parked cases show no reliable gain. At 30 updates per second, each interval has about 33.3 ms of wall time for the entire game. The 130-part launch leaves little headroom on this machine. The 1,026-part powered examples still require more CPU than that budget even without rendering. These short trials measure specific portions of each flight. They do not predict frame rates.

A separate Godot static-memory measurement held the rows for one step. With tracing off and 2,048 rigid points, the old objects retained 10,723,608 bytes after warmup and the packed rows retained 743,720 bytes. Three points measured 15,792 and 4,040 bytes. This counts neither the rest of the vehicle nor the peak allocation during array growth. Detecting repeated motors uses a temporary set during layout binding. While calculating demand, the extra dictionary references at most one rating per distinct active model.

## Reproduction and exactness

Use the same executable and project data on both sides. The commands below run the independent 19-scenario trace comparison. For an integrated history use the corresponding revisions, supplying the identical measurement files in both archives. Counts in the optional [benchmark](../../tools/bench_live.gd) are pairs and 30 Hz intervals. Omit `--thread-time` to measure elapsed time instead of Linux thread time.

```sh
set -e
out=$(mktemp -d)
export XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
candidate=$(git log --diff-filter=A -1 --format=%H -- core/rigid/contact_rows.gd)
for version in before after
do
  revision="$candidate"
  if [ "$version" = before ]; then revision="$candidate^"; fi
  mkdir "$out/$version"
  git archive "$revision" project.godot core | tar -xf - -C "$out/$version"
  git archive "$candidate" tools/bench_live.gd tests/drafting/planning_cases.gd tests/rigid/live_case.gd |
    tar -xf - -C "$out/$version"
  nice -n 10 godot --headless --path "$out/$version" -s tools/bench_live.gd \
    -- --thread-time spire/launch/60 swift/launch/40 spire/stage/24 \
    4/air/32 4/stage/12 16/launch/8 16/idle/4 16/parked/30 \
    64/launch/6 64/air/12 64/vacuum/12 64/cut/8 64/stage/8 128/air/6 \
    512/launch/2 512/air/3 512/stage/2 512/idle/1 512/parked/6 > "$out/$version.log"
  grep '^TRACE ' "$out/$version.log" > "$out/$version.trace"
  grep '^LIVE ' "$out/$version.log"
done
diff -u "$out/before.trace" "$out/after.trace"
```

All 19 digests matched, covering 314 records of complete state, snapshot, reason and ordered events. Another 698 records from the matched timing trials and 384 from angled impacts with gear, wind and load instrumentation also matched byte for byte. Of those impact samples, 358 had a positive ground reaction. The [workshop replay](../../tools/bench_assembly.gd) matched all 36 prior signatures, including the 1,026-part design, exact wire text, powered release and both restored bodies.

The seven standard flights, full catalogue trace, guided Spire ascent and Swift circuit reproduced the [existing solver signatures](rigid-profile.md). Spire finished its 500-second trial with periapsis 149,971.985 m, apoapsis 150,007.848 m and 2,920.645 kg of fuel. Swift completed takeoff, turn and approach and was parked on the runway at 330 s. Both guided trials included four restores.

Run `python3 tools/check.py --suite live_solver --phase-timeout 0` and the same command with `solver_exact` for focused checks. The [live tests](../../tests/rigid/live_solver.gd) compare the actual demand with direct catalogue calls, including a stateful replacement, pressure and Mach changes, mixed jets and rockets, separation, independently mutable ratings and subsequent reconfiguration. They compare split intervals and resumed flight through release. Restore builds the top-level telemetry dictionary in a different insertion order, so this check compares every field by name and bytes and the complete ordered snapshot separately. The independent mass balance allows relative roundoff of 10⁻¹⁴ from separately summed debits. All before-and-after trajectory comparisons require identical bytes. The [equation tests](../../tests/rigid/solver_exact.gd) construct independent axes and run the ten passes against the original vector equations with zero tolerance.

An isolated integration with the expanded propulsion catalogue compared four copies of each of 107 motor models at six combinations of pressure, density and Mach number. All 642 demand records matched direct catalogue calls. Three further trials shared two feeds among four Cinderleaf, Juniper or Sundew engines. Each resumed from a partial-tick save and depleted oxygen during a physical step. All 36 samples matched the custom library performing every lookup, including state, snapshot, ordered events and the vacuum budget.

Nine focused suites passed 2,120 checks on the final solver. The counts were `anchored_air` (153), `exposure` (125), `live_solver` (185), `load_paths` (308), `pad_kinematics` (362), `propulsion` (223), `rigid` (238), `solver_exact` (129), `solver_performance` (397). The benchmark remains optional.
