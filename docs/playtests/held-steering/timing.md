# Five-flight save timings

[Steering test guide](README.md) · [Matched writes](matched.csv) · [Earlier writes](earlier.csv)

Saving with **W** held took a median **103.3 ms** on the merge and
**107.0 ms** on its parent in the quieter test. The measured difference
changed direction between passes after accounting for the controls.
These runs cannot establish a consistent speedup or slowdown.

The pitch result was consistent. Saving with W held left live pitch at
+1.00 on both builds. The saved value was +1.00 on the parent and 0.00
on the merge. Setting +1.00 with the slider saved +1.00 on both builds.
Every measured file was 74,107 bytes.

## A matched comparison

Each row summarizes 12 writes per build. Brackets give the middle half
of elapsed times in milliseconds.

| Input | Parent median [Q1–Q3] | Merge median [Q1–Q3] |
| --- | ---: | ---: |
| Neutral | 90.4 [84.0–97.4] | 83.0 [81.7–100.2] |
| Hold W | 107.0 [85.7–161.6] | 103.3 [101.4–123.5] |
| Full slider | 87.2 [83.7–99.2] | 89.0 [81.8–98.2] |

To compare the work specific to a held key, subtract the control time
from the W time **inside each block**. Match the pass and block across
builds, then subtract the parent's difference from the merge's. A positive
value means the extra time for W grew on the merge.

| Control | Median difference [Q1–Q3] ms | Forward median ms | Reverse median ms |
| --- | ---: | ---: | ---: |
| Neutral | +13.8 [−39.1–43.0] | −12.4 | +19.5 |
| Full slider | −2.0 [−48.9–23.6] | −12.8 | +25.0 |

The 12 paired differences come from just two processes per build.
The brackets show the spread of the readings. Estimating a repeatable
effect would require more independent runs.

## Repeat the comparison

Use the [parent](https://github.com/NightTrek/open-space-program/tree/d9bc91af65482d5a7f061c795f97d31b652fc058)
and the [merge](https://github.com/NightTrek/open-space-program/tree/d01539d9fa8f48151a6717600ce8d2b8564a9826).
Use a new disposable profile for each process. This exercise overwrites
the active workshop and its backup.

1. Use Godot 4.7.2 on Linux, headless with a single scene thread, pinned
   to one logical CPU. Stop other test and recording jobs. Roll out Spire,
   Swift, Spire, Swift and Spire. Pause on the last vehicle at tick zero.
   Save the neutral workshop once.
2. Before each trial, write the neutral workshop twice to the same slot
   and check that both the primary and backup match the neutral digest.
   Keep the same session and active ship. Wait two process frames for
   neutral (N), hold W (W), or drag Pitch fully right (S), allowing the
   same two frames in each case.
3. Measure from immediately before calling `write_save()` to its return
   using Godot's microsecond clock. This includes the confirmation and any
   waiting. Outside the timer, verify the live pitch and read both files
   into separate workshops. Check that the backup still matches neutral.
   Release W or click **Centre** after the trial. Restore both generations
   in the running game after the final block.
4. Use NWS as a warmup in every process. Measure NWS, WSN, SNW, NSW,
   SWN and WNS in that order on the parent and then the merge. Run the
   merge and then the parent with the six measured blocks in reverse
   order. Keep the letters within each block in their original order.

The one-minute load average at the process boundaries ranged from 1.36
to 2.09. The [matched CSV](matched.csv) includes the 12 warmups, marked
with `warmup=1`. Use the 72 rows with `warmup=0`. The tables count blocks
from one and the CSV from zero.

<details>
<summary>All 72 elapsed times in milliseconds, in run order</summary>

| Build | Pass | Block | Order | Write 1 | Write 2 | Write 3 |
| --- | --- | --- | --- | ---: | ---: | ---: |
| Parent | Forward | 1 | NWS | 89.026 | 84.441 | 84.389 |
| Parent | Forward | 2 | WSN | 162.350 | 88.995 | 79.790 |
| Parent | Forward | 3 | SNW | 81.485 | 89.382 | 93.567 |
| Parent | Forward | 4 | NSW | 96.793 | 106.050 | 120.344 |
| Parent | Forward | 5 | SWN | 84.872 | 86.170 | 125.254 |
| Parent | Forward | 6 | WNS | 161.336 | 108.528 | 87.311 |
| Merge | Forward | 1 | NWS | 80.605 | 114.476 | 117.970 |
| Merge | Forward | 2 | WSN | 101.668 | 75.932 | 115.882 |
| Merge | Forward | 3 | SNW | 91.048 | 133.973 | 102.762 |
| Merge | Forward | 4 | NSW | 68.711 | 81.512 | 102.799 |
| Merge | Forward | 5 | SWN | 120.551 | 99.891 | 82.307 |
| Merge | Forward | 6 | WNS | 97.903 | 82.029 | 76.677 |
| Merge | Reverse | 1 | WNS | 103.772 | 83.682 | 81.946 |
| Merge | Reverse | 2 | SWN | 85.495 | 107.290 | 95.026 |
| Merge | Reverse | 3 | NSW | 80.166 | 86.896 | 192.664 |
| Merge | Reverse | 4 | SNW | 91.571 | 82.306 | 100.738 |
| Merge | Reverse | 5 | WSN | 165.577 | 236.766 | 92.770 |
| Merge | Reverse | 6 | NWS | 147.183 | 150.450 | 91.237 |
| Parent | Reverse | 1 | WNS | 164.125 | 98.334 | 170.195 |
| Parent | Reverse | 2 | SWN | 74.863 | 74.548 | 84.148 |
| Parent | Reverse | 3 | NSW | 83.664 | 96.902 | 126.895 |
| Parent | Reverse | 4 | SNW | 130.236 | 91.455 | 92.752 |
| Parent | Reverse | 5 | WSN | 84.366 | 87.047 | 82.333 |
| Parent | Reverse | 6 | NWS | 97.055 | 299.115 | 79.534 |

</details>

## Earlier run under load

The first runs grouped saves by input. Each group used a separate slot,
two warmups, then five consecutive saves. The previous file came from the
same input. Three rounds rotated the order of the groups. Each cell below
summarizes 15 timed writes in milliseconds.

| Input | Parent median [Q1–Q3] | Merge median [Q1–Q3] | Change in median |
| --- | ---: | ---: | ---: |
| Neutral | 318.9 [230.5–377.4] | 519.8 [350.9–603.5] | +201.0 |
| Hold W | 278.6 [245.3–390.6] | 499.5 [359.5–616.2] | +220.9 |
| Full slider | 320.1 [226.8–373.0] | 345.1 [240.0–424.5] | +24.9 |

Load averaged 10.30 to 13.44 at process boundaries. Neutral saves also
took much longer. Load, grouping and the previous file contents all
differ from the matched test. Keep the two series separate. The
[earlier CSV](earlier.csv) includes 36 warmups with negative sample
numbers and all 90 timed saves.

<details>
<summary>All 90 elapsed times in milliseconds, in run order</summary>

| Round | Build | Input | Write 1 | Write 2 | Write 3 | Write 4 | Write 5 |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | Parent | N | 512.553 | 492.128 | 361.308 | 395.758 | 375.344 |
| 1 | Parent | W | 389.200 | 393.909 | 451.080 | 392.081 | 308.794 |
| 1 | Parent | S | 311.289 | 364.726 | 221.485 | 178.744 | 152.088 |
| 1 | Merge | N | 639.707 | 519.840 | 1057.926 | 572.461 | 317.358 |
| 1 | Merge | W | 499.491 | 723.952 | 582.722 | 239.590 | 276.401 |
| 1 | Merge | S | 193.084 | 206.638 | 570.858 | 754.559 | 247.321 |
| 2 | Merge | W | 659.410 | 423.191 | 242.542 | 295.887 | 428.279 |
| 2 | Merge | S | 345.059 | 369.884 | 221.975 | 572.567 | 412.788 |
| 2 | Merge | N | 334.353 | 296.634 | 373.628 | 618.689 | 367.417 |
| 2 | Parent | W | 223.586 | 255.498 | 218.258 | 235.033 | 278.600 |
| 2 | Parent | S | 361.043 | 459.144 | 412.743 | 232.076 | 320.145 |
| 2 | Parent | N | 301.463 | 318.860 | 199.782 | 213.039 | 203.462 |
| 3 | Parent | S | 381.257 | 337.023 | 182.721 | 397.155 | 306.284 |
| 3 | Parent | N | 379.366 | 199.124 | 328.896 | 269.466 | 247.891 |
| 3 | Parent | W | 463.275 | 266.125 | 311.838 | 268.494 | 220.256 |
| 3 | Merge | S | 301.927 | 358.751 | 317.277 | 232.665 | 436.197 |
| 3 | Merge | N | 326.763 | 407.690 | 680.675 | 566.015 | 588.371 |
| 3 | Merge | W | 567.902 | 633.333 | 449.634 | 599.083 | 651.867 |

</details>

## Read the data

The CSV build names `base` and `held` refer to the parent and merge.
Use `us / 1000` for elapsed milliseconds. The separate `cpu_ns` estimate
uses Linux scheduler readings just outside the timed interval on the main
thread. It can slightly exceed the elapsed reading. For the tables,
sort the full-precision values and interpolate at 25%, 50% and 75% of
the distance between the first and last indices. Round only for display.
