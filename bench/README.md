# Berth rendering workload v1

Run from the Godot project root. Use the same build and adapter for comparisons.

```sh
godot --headless -s tests/bench.gd
godot --headless -s bench/run.gd
godot --resolution 1920x1080 --disable-vsync -s bench/run.gd -- --smoke
godot --resolution 1920x1080 --disable-vsync -s bench/run.gd > berth.log
```

The BENCH line contains JSON. A headless driver produces an explicit unsupported record without samples. Smoke mode warms up for 0.5 s and measures 2 s. The full command warms up for 30 s, then follows a deterministic camera path over 180 s. Collect three full runs, recording OS driver version and power settings alongside results. Confirm actual resolution and vsync_mode (0 for off).

Each frame_ms value measures wall-clock time between post-draw callbacks including game-side updates. Percentiles use nearest rank. These are frame intervals, not isolated GPU timings. Do not use software rendering or a debug build for the production engine decision.

The scene uses 750 station pieces with rotating arrays and emissive windows, a 100-piece approaching tug and eight traffic proxies. It measures geometry, lighting, transform updates and camera motion. Detailed interiors, contact physics and origin rebasing still need the later integrated workload.
