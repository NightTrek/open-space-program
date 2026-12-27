# M57-03 · Browse the full part shelf

From the project root use Python 3.10+ and Godot 4.7.2 stable (`GODOT` can name
the executable). The rendered run needs a display. Leave the window undisturbed.

```sh
bench=tools/benchmarks/part_shelf/run.py
python3 "$bench" --changed
python3 "$bench" > headless.json
python3 "$bench" --rendered > rendered.json
python3 "$bench" --compare headless.json rendered.json
python3 -B tools/benchmarks/part_shelf/check_compare.py headless.json rendered.json
```

The first command **should exit 1** with `MISMATCH warm.preview expected flask, got cistern`.
It clicks Cistern on the return visit in the vertical bay. This negative control
must fail before producing timings. Run the other commands separately.
The last command checks the comparator using altered copies of the saved
reports in memory. It leaves the originals untouched and starts no game.

Each mode starts a fresh process and disposable profile per bay. Keep Spire
in **Vertical bay** or click **Aircraft bay** to open Swift. The sandbox
retains Spire's cached meshes on that switch. Compare like bays across modes.
Select Drum, type `tank` one key per frame, wheel down and up, then select Flask.
Click **Clear**, switch categories to Engines and Tanks, pick Drum, clear again
and repeat. Cold means the first Flask preview in this process. Warm revisits
the same mesh. The OS file cache and shader cache may already be warm.

Inspect `trace` before `times`. Each step records visible IDs, selection,
inspector, preview, live node count, Godot's resource monitor and the studio's
mesh cache size. The monitor misses short-lived allocations. `restyled` counts
rows whose normal style changed while part ID, pin, selection and subtitle
stayed the same. Comparison first checks that both modes have the full
route with matching labels, ordered actions and required fields. It compares
step identities and mesh counts in both bays. At `cold.preview` and
`warm.preview`, the first visible row, selected row, shelf, inspector and
preview must all identify Flask, even if both files agree on a different
part. Selection errors name the bay and step. No summary or timing table
appears until both bays pass. Browsing must leave the design intact.

All times are elapsed microseconds from sending input. `filter_us` ends at
the search signal after the shelf binds its rows. `dispatch_us` includes the
press and release. A category sample times confirmation only. `frame_us`
ends at the next process frame, including scheduling waits. `row_draws` counts
canvas draw signals even headless. Only the displayed run records the
`post_draw_us` frame callback and whole-frame draw calls. These measure
engine activity, with no claim about physical display latency or GPU time.

## Results on `9aa3feb`

All IDs and resource counts matched across modes for 23 vertical and 24
aircraft steps. The first deliberately changed run failed at `warm.preview`
with Cistern instead of Flask, before any timing comparison.

In both bays the results went from 504 to 491, 317, 200 and 139. Each pass
finished on `flask` in the row, shelf, inspector and preview. The first Flask
preview grew the mesh cache from 7 to 8 for Spire and 17 to 18 for Swift.
The return visit reused the mesh. Both modes ended at 343 monitored
resources with 267 nodes for Spire and 315 for Swift.

The first costly shelf action after setup, **selecting Drum**, already
restyled five unchanged rows. The first **t** left all six rows
unchanged yet replaced their normal styles and drew all six again. Counts
of restyled rows across the four keys were 6, 4, 6, 6 on both passes.

The code explains where to investigate. `Catalog.search` scans cached entries,
`shelf.gd` binds every visible row and `part_row.gd` calls `UI.paint` and queues
a redraw. On **Clear** with text present, the search signal fired before
dispatch ended. The source shows a filter call from that signal and another
after `reset_filters()`. The timings include other work and scheduling waits.

A separate untimed check read the rows inside `text_changed` and just after
the click. With search alone, both reads showed 1–6 of 504. Starting on
page two of Tanks with `tank` typed, the callback saw 1–6 of 93 before the
click finished at 1–6 of 504. Each Clear emitted one search signal. All six
normal styles changed both before and after that signal observer. Empty
and Flask previews stayed intact. The timed script omits those extra reads.

### One run per mode and bay

Linux, Xeon Platinum 8370C, Godot 4.7.2 stable, `nice -n 8`. Headless used
the 64×64 dummy window. X11 rendered at 1280×800 on llvmpipe (LLVM 19.1.7).
The modes overlapped on a busy shared CPU. Scheduling and software rendering
can add substantial waits. Scene opening alone took 230–320 s headless and
551–602 s rendered. Repeat on dedicated hardware before making a speed claim.

Times below are **seconds** to the next process frame, except the filter
column which ends at the signal. Pairs are cold / warm. Each key column is
the median of the four letters in `tank`. Every sample spanned one process frame.

| Bay | Mode | Drum | Key to filter | Key to frame | Flask to frame | Draw calls at Flask |
|---|---|---:|---:|---:|---:|---:|
| Vertical | Headless | 2.25 | 1.67 / 1.76 | 1.94 / 1.98 | 0.95 / 1.15 | — |
| Vertical | X11 | 46.06 | 2.41 / 3.36 | 5.86 / 7.35 | 25.13 / 17.19 | 368 / 368 |
| Aircraft | Headless | 4.09 | 2.66 / 4.01 | 3.05 / 4.74 | 4.70 / 5.60 | — |
| Aircraft | X11 | 60.41 | 4.85 / 1.09 | 7.24 / 2.46 | 14.16 / 17.26 | 392 / 392 |
