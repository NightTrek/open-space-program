# Crowded chart replay

Run from the project root using standard Godot 4.7.2. The fixture test checks repeatability and nearest-rank percentiles. The headless replay checks both sizes and every input and emits no frame timings.

```sh
godot --headless -s tools/benchmarks/chart/test.gd
godot --headless -s tools/benchmarks/chart/run.gd
godot --rendering-method gl_compatibility --audio-driver Dummy --resolution 320x200 --disable-vsync -s tools/benchmarks/chart/run.gd -- --smoke
```

Omit `-- --smoke` for the longer workload. Read the `BENCH` JSON line and check the exit code, `failures` and engine diagnostics. Use matching engine builds, renderer, host window size and power settings for comparisons. The host window previews a SubViewport. The two measured render targets are **800 × 500** and **1280 × 800** pixels. Both use the deck's 1280 × 800 logical coordinates and 736 × 341 logical plot. The test verifies both target sizes.

## Synthetic example

At epoch 0 s, four single-pod articles share one synthetic Vela launch. The first is selected. Each fixture starts at periapsis with eccentricity 0.025. The inertial frame uses −X north, +Y at longitude zero and −Z east. Set the speed to `sqrt(1.025 * mu / radius_m)` using the production Vela gravitational parameter. The chart receives each full state through the ordinary flight deck.

| Flight | Piece | Label | Radius (m) | East angle (°) |
| --- | --- | --- | ---: | ---: |
| 1 | 0 | sparse-00 | 1,800,000 | 0 |
| 1 | 1 | sparse-01 | 1,803,000 | 90 |
| 1 | 2 | sparse-02 | 1,806,000 | 180 |
| 1 | 3 | sparse-03 | 1,809,000 | 270 |

The two crowded sets each have 24 pieces with the same 3 km radius increment. The clustered group uses a 0.35° step and the offscreen group uses a 15° step with 2,200 km added to each nonzero even piece's radius. No random seed, save or external assets are used. The flight clock stays paused and each article snapshot is compared before and after the replay.

## Actions and observations

Each action starts from Fit and gets one untimed setup frame before warmup. The anchor is the fourth sample after the start of the active curve, near the cluster. Even-length sequences alternate the two states. A view record describes each distinct set of visible counts in the first two measured frames.

| Action | Work per frame |
| --- | --- |
| idle | Retain the stationary view at 1× without forcing a redraw. |
| zoom | Wheel up and down about the same world point, alternating 1.21× and 1×. |
| drag | At 1.4641×, pan 12 logical pixels right and 6 down, then back. |
| pin | At 1.4641×, click alternating samples on the active trajectory. |
| select | Open Flights and choose the other of pieces 0 and 1 in the same frame. Changing the active craft refits the chart. |

Clicking a path pins an instant on the selected trajectory. The Flights list owns spacecraft selection and shows the deterministic labels. Other chart paths use diamonds and dashes. The replay verifies flight ID, piece, craft identity and initial position, tracks the world anchor through wheel and drag input, and checks the pinned world position. It sends C twice to cycle cameras, Escape to dismiss Flights and Tab then Enter from the focused first row to select the second. These are Godot viewport events.

`icons` and `event_labels` count eligible positions using the plot's own insets. Overlapping icons count separately. `vertices` counts projected samples inside the plot and `tracks_with_vertex` counts paths with at least one such sample. A segment can intersect the clip without an endpoint inside. These counts describe the chart geometry. Pixel coverage and occlusion are unmeasured.

## Reading the timings

Smoke runs discard two warmup frames per action and retain eight. Longer runs discard 12 and retain 120. The report includes raw `frame_ms` and nearest-rank p50, p95, p99 and maximum. At eight samples both upper percentiles equal the maximum. Use the smoke run to verify instrumentation. Frame time runs from just before input until the next Godot post-draw callback. The interval includes deck updates, renderer work and scheduling. View counting and comparisons happen outside the timed interval.

For each percentile, take the smallest one-based rank that covers that percentage of the sorted samples. With 120 frames, p50, p95 and p99 use the 60th, 114th and 119th values respectively. The same rule applies to the CPU metrics, which the report stores as summaries only.

CPU samples use microseconds. The timed subclasses call the production implementations. A zero can indicate a cached frame, an omitted phase or work below timer resolution.

| Metric | Scope |
| --- | --- |
| input_us | Input dispatch including synchronous updates, sampling, fitting and reprojection. |
| sample_us | Sampling coast trajectories and collecting events. |
| fit_us | Choosing axes, extent, origin and scale. |
| projection_us | Chart reprojection including shader parameters, hover and redraw requests. |
| routes_us | Plot drawing and canvas command submission excluding the event label routine. |
| labels_us | Event label placement and drawing together. |
| legend_us | Legend measurements and drawing together. |

Do not add nested timings. The renderer exposes no isolated GPU submission time here. Software runs and an unverified adapter give no physical GPU evidence. Check driver warnings even when Godot reports a requested V-Sync mode. This workload sets no frame budget.

## Software smoke example

This run used the production chart at `9f8f1e6`, Godot 4.7.2 stable, Linux X11, OpenGL compatibility and Mesa llvmpipe with two worker threads. The shared host also ran headless checks. The driver warned that it could not change V-Sync even though Godot reported mode 0. Treat these observations as a check of the measurement path. They do not predict performance on a physical GPU.

Each timing cell is **p50 / p95 in milliseconds**, over eight frames after two warmup frames. The p99 and maximum equal the p95 at this sample count. Icons count the initial view. All 24 clustered markers stayed inside the plot. The partly offscreen case fell to nine eligible icons during the drag. The two sizes agreed on all visible counts and selected IDs.

| Target | Group | Icons | Idle | Wheel | Drag | Pin | Switch |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 800 × 500 | sparse | 4/4 | 292.4 / 440.5 | 390.2 / 602.8 | 320.1 / 446.1 | 261.9 / 358.7 | 437.3 / 618.3 |
| 800 × 500 | clustered | 24/24 | 383.0 / 474.3 | 685.6 / 897.1 | 639.6 / 766.9 | 608.8 / 812.1 | 720.4 / 1152.5 |
| 800 × 500 | offscreen | 18/24 | 369.0 / 484.8 | 610.4 / 794.1 | 609.7 / 831.9 | 692.3 / 1142.6 | 874.4 / 1421.9 |
| 1280 × 800 | sparse | 4/4 | 661.8 / 847.6 | 583.3 / 827.2 | 652.9 / 858.7 | 538.8 / 709.2 | 570.6 / 884.6 |
| 1280 × 800 | clustered | 24/24 | 766.4 / 855.3 | 1139.4 / 1310.7 | 989.1 / 1750.7 | 1440.7 / 1883.4 | 1236.2 / 1798.7 |
| 1280 × 800 | offscreen | 18/24 | 375.6 / 592.0 | 703.9 / 996.4 | 1010.0 / 1558.9 | 857.2 / 1289.1 | 1310.4 / 1510.2 |

During a clustered drag at 1280 × 800, median CPU-side elapsed time was 45.792 ms for reprojection, 179.167 ms for plotting and canvas submission, and 0.648 ms for event label layout and drawing. The drag reused the existing coast samples. Switching pieces rebuilt the forecasts, with a median 164.515 ms in sampling and 0.701 ms in fitting. Repeat the longer run under controlled conditions before deciding where to optimize.
