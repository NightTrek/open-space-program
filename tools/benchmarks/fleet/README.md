# M57-02 · Measure a busy flight range

Run from the repository root with Godot 4.7.2 stable and Python 3.10+.
These optional measurements have no performance thresholds.

```sh
godot --headless -s tools/benchmarks/fleet/check.gd
godot --headless -s tools/benchmarks/fleet/check.gd -- --negative
python3 -B tools/benchmarks/fleet/test_run.py
python3 tools/benchmarks/fleet/run.py --hardware "shared Linux VM" --samples 3 --ticks 6 4 8 16
```

The first command compares two independently built ranges at ticks 0, 1 and 2.
The second **should exit 1**. It commands half throttle on the watched rocket
in one run only. The first compared sample after that command differed at
`tick 1 flight 1 body 0 velocity_mps`. A load error or a different failure
doesn't establish the negative control.

The Python tests feed partial or inconsistent samples to the results reader.
Before publishing any samples it checks the continuity of the timed traces,
presence of each counter, checkpoint size, switch count and snapshot digests.
Zero elapsed microseconds are legal. Unsupported memory counters use `null`.

Replace the hardware label with your machine class. Set `GODOT` to an absolute
executable path for the Python runner if needed. It uses one headless process
and a fresh temporary profile. Each sample has its own new checkpoint. The
profile and checkpoints are discarded on exit.

## What flies

The positional numbers are flight counts. Every block of four on Vela starts
at the same epoch with a staged, full-throttle Spire, an untouched Spire on
the pad and both live spacecraft from Practice docking coasting in orbit.
Additional blocks repeat this layout. A remainder of one, two or three gets
one powered Spire and zero, one or two pad vehicles. Four flights supply the
smallest complete scenario. For a different mix try `4 5 7 12`.

Two ranges watch opposite ends of the roster. Every call advances the whole
range by one 120 Hz tick. The check compares flight IDs, each body number and
its complete live state, including solved tick, pending fraction, frame,
position, velocity, attitude, controls, mass, fuel and thrust. Only the
selected flight index is omitted from the range snapshot comparison. The
expected selections are checked independently at every tick. Pair state,
controller records and events must also match.

After `--ticks` steps the first range saves through the normal workshop
checkpoint writer. A fresh workshop reads it, including selection. Both
originals and the restored range run another `--ticks` steps. Every tick must
match, and final lossless snapshot digests must agree across repeated samples
of each size. There are no random inputs.

## Read a report

- `BUILD` records the revision, local changes flag, engine, CPU, OS, hardware
  description and inputs. `SAMPLE` preserves the raw wall times in microseconds.
- Setup builds the first workshop and its roster. First and last time the two
  selections' separate calls to `Runway.advance`. They alternate which one
  goes first. Resumed measures the extra copy after reload. Timers exclude
  state comparisons and engine startup.
- Selection is a batch of 1,024 alternating `Runway.select` calls with no
  time advance. The summary divides by the batch size. Loop and timer costs
  remain, particularly visible for these short operations.
- Snapshot copies the complete workshop in memory. Save includes another
  snapshot, encoding, write and read-back validation of a fresh file. Resume
  includes workshop construction, disk read, decoding and restore. OS caches
  may serve reads. No existing save or backup rotation is exercised.
- Memory samples bracket setup of **one** roster, before its comparison copy
  exists. Godot static allocation and Linux process RSS are separate byte
  counts. Checkpoint bytes measure disk size. Unsupported counters read
  `null`. These samples do not measure peak usage or GPU memory.
- The final table gives medians. With the example arguments, each size has
  three setups, selection batches, snapshots, saves and resumes, plus 36
  first, 36 last and 18 resumed tick measurements. The first setup includes
  lazy initialization. Later samples share caches and allocator history.
  Repeat one size per invocation to compare first setups.

## Example observations

The command above ran on the game at `9aa3feb10e1ea415ec7c9c5346fd6e2d4d065bda`
with this benchmark added locally. Godot 4.7.2 stable `ed1daf0bf` reported a
Xeon Platinum 8370C and five logical processors on a shared Linux x86-64 VM.
The container had a four-CPU quota and a 16 GiB memory limit.

| Flights | Setup ms | First ms/tick | Last ms/tick | Select µs | Snapshot ms | Save ms | Resume ms | Resumed ms/tick |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 4 | 914.91 | 67.37 | 73.24 | 6.38 | 23.07 | 1,701.30 | 572.40 | 58.49 |
| 8 | 820.03 | 134.54 | 139.30 | 6.44 | 60.96 | 2,158.05 | 1,196.66 | 112.52 |
| 16 | 2,511.55 | 267.02 | 255.55 | 34.03 | 104.31 | 4,097.32 | 3,083.33 | 290.91 |

| Flights | Median Godot allocation change (bytes) | Median RSS after setup (bytes) | Checkpoint (bytes) | Final SHA-256 prefix |
|---:|---:|---:|---:|:---|
| 4 | 433,732 | 112,148,480 | 48,398 | `24a7e01c9831` |
| 8 | 836,904 | 112,164,864 | 93,553 | `7d65a7b0d2e2` |
| 16 | 1,643,312 | 113,537,024 | 183,883 | `8716db2ca4c3` |

All nine trials matched through tick 12, including the reload at tick 6.
The first four-flight setup added 5,846,748 Godot bytes. RSS showed zero
change across several later setups despite additional Godot allocations.
Other jobs shared the CPU. Four-flight ticks watching the first vehicle took
11–460 ms. This variation precludes ranking the selections or estimating
desktop frame rate from these samples.
