# Flight solver performance

**Pending human review.** This proposal changes how the test range evaluates its [existing six-axis flight model](rigid.md). Timing numbers are observations. No performance gate, part limit, gameplay restriction, save migration or change to the integration rate is proposed.

## Where the time went

At 120 Hz a 30 Hz display update usually contains four physics ticks plus a fresh instrument reading. A large powered assembly repeatedly looked up the same dimensions, transformed the same surfaces and scanned every row for a handful of engines, tanks or reaction wheels. Swift spent much of a runway tick applying the suspension and friction constraints at its three wheels. The separated booster spent a larger fraction of its time transforming angular momentum.

Each craft now builds a private, ordered layout from the bound assembly. The mass calculation reads live fuel on each pass and retains the original order of the centre and tensor reductions. The aerodynamic calculation reuses body geometry, exposed areas and transformed foil axes. It still measures local flow, rotation, incidence, actuator demand and canopy deployment on each step. The assembly and aerodynamic inspection functions remain usable separately.

The feed, ignition and wheel lists retain live part references. A lit motor stays eligible even with an empty tank or a closing throttle. The lists are rebuilt on configuration, restore and both sides of a separation. Failed restores retain the previous layout. Only the original physical state enters a save. Installed geometry and enabled flags are fixed until a rebind, as in the assembly contract. A future in-flight fitting or damage command that changes those properties would need to rebuild the layout.

Quaternion rotation and spin use binary64 scalar intermediates. The contact solve uses typed constraints and records ground clearance in the initial geometry pass. It still evaluates the same points and all ten friction iterations, or the same simultaneous solution on a centred flat base. Analytic coasts retain their original epoch and propagator. Instrumented flights retain full thermal and structural sampling.

## Reproduce the comparison

Use an integrated range checkout with the same Godot 4.7.2 executable, catalogue, drafting presets and flight computer in both copies. The following example changes only the solver files in a disposable reference copy. Set `base` to a local revision containing the prior solver. The original measurements used `67f3d8a`.

```sh
set -e
base=67f3d8a
out=$(mktemp -d)
mkdir "$out/before" "$out/after"
git archive HEAD project.godot core client tools tests | tar -xf - -C "$out/after"
cp -R "$out/after/." "$out/before/"
git archive "$base" core/rigid | tar -xf - -C "$out/before"
for side in before after
do
    (
        cd "$out/$side" || exit 1
        godot --headless -s tools/bench_solver.gd -- --trace > ../"$side.trace"
        godot --headless -s tools/bench_solver.gd -- --orbit > ../"$side.orbit"
        godot --headless -s tools/bench_solver.gd -- --profile 3
        godot --headless -s tools/bench_solver.gd -- 3
    )
done
diff -u "$out/before.trace" "$out/after.trace"
diff -u "$out/before.orbit" "$out/after.orbit"
python3 tools/check.py --suite solver_performance --phase-timeout 0
```

The timing command discards five warmup frames per workload. Each reported sample averages 90 frames of a fresh craft. Construction, reload tests and hashing run outside timed intervals. The default clock measures wall time. Add `--thread-time` on Linux to measure scheduled CPU runtime on the calling thread. This optional clock reads only the first field of the current thread's scheduler statistics. It excludes time waiting for the host to schedule the process. Host contention can still affect CPU speed. The profile option times repeated kernel calls on fixed inputs and includes call overhead. Those timings cannot be summed into an end-to-end frame duration.

## Observations

The trial ran both revisions in six batches (before, after, after, before, after, before) on a shared Linux host. Each batch used `--thread-time 3`. The table gives median microseconds of calling-thread CPU time per frame across nine samples per revision. The ratio divides the reference median by the updated median.

| Workload | Prior μs | Updated μs | Ratio |
| --- | ---: | ---: | ---: |
| Spire from rest | 2,417.5 | 2,072.8 | 1.17× |
| Swift runway | 6,984.0 | 4,148.8 | 1.68× |
| Swift bank | 3,517.2 | 2,162.5 | 1.63× |
| Spent booster | 1,089.3 | 835.7 | 1.30× |
| 103-part assembly | 10,698.7 | 4,062.8 | 2.63× |
| Instrumented Spire | 4,480.0 | 3,843.1 | 1.17× |
| 102-day coast | 259.2 | 144.3 | 1.80× |

The 103-part samples ranged from 8,881 to 18,812 μs before and 3,008 to 6,737 μs after the change. Other ranges overlapped. Wall-clock measurements varied considerably under shared load, including an earlier run in which the updated instrumented workload and Spire launch took longer. Use a quiet dedicated host for a deployment estimate. The measurements exclude rendering and craft binding. The layout adds memory and setup work proportional to the parts and surfaces.

The timing workloads cover launch from rest, runway acceleration, a powered bank with gear retracted, a detached stage after its final 20 kg of fuel have burned, and a 103-part powered Spire assembled with six radial rings of 16 battery modules. The instrumented flight records heat and joint loads. The coast advances a circular 150 km orbit by 102 days per call, equivalent to 1,057,536,000 ticks. It measures a long jump with analytic free rotation. Asymmetric tumbling can still require explicit rotational steps.

## Numerical evidence

The trace command compares binary fingerprints of full state, readouts, physical saves, event arguments and errors. It samples 120 intervals per workload with a partial tick, mid-flight restore, live controls and a separate staging check. It also reuses one craft ID across every catalogue part, applies identical operating commands and captures the active and restored result. The launch comparison advances 500 one-second intervals under the real flight computer, captures the released booster and all controller snapshots, and reloads at 72, 152, 220 and 316 seconds.

On Godot 4.7.2, all seven workload traces, the 460-part catalogue sweep and the complete 500-second guided flight matched the prior solver byte for byte. The 150 km launch ended with a periapsis of 149,971.984823 m, an apoapsis of 150,007.848203 m and 2,920.645139 kg of propellant. Both runs produced the following SHA-256 fingerprints of the streamed Godot binary records.

| Stream | Digest |
| --- | --- |
| Catalogue | `5f48d8096e5cf9f0a3b279895660eabf44e9e17051efbce0802c35144bebd774` |
| Guided flight | `f58f4623cdb6378bf9886c7c046dc7094c9e9bf98093d44cd1f203924d417f36` |

The focused test checks the live role lists, an independent mass and tensor reduction, forces, wheel torque, spool-down, a failed restore, exact replay, separation, the analytic epoch and the catalogue sweep. The reference formulas include edge cases for signed zero and tiny spin. The traces provide differential evidence on this engine and these trajectories. A different catalogue or platform may produce different fingerprints. Compare both solver versions under the same conditions before attributing a difference to physics.
