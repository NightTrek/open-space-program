# From a parking orbit to Orra

[Watch the 35-second flight map comparison](Open-Orbit-Worlds.mp4) ·
[English captions](Open-Orbit-Worlds.srt) ·
[Input and camera trace](map-inputs.csv)

Start in Spire’s 150 km orbit. The first six seconds show the
[previous map](https://github.com/NightTrek/open-space-program/tree/d12caa1fda67cff0e6804c9ac102eb7a372d1676).
At 0:06 the same flight starts again with the wider map. Check the clock,
the pinned high point and the distance bar as you zoom.

| Wheel steps out | Earlier map | Wider map | What to check |
| ---: | --- | --- | --- |
| 12 | [2.54 s](before_moon.png) | [8.54 s](after_moon.png) | Skein and its path around Vela |
| 44 | [4.38 s](before_annual.png) | [10.38 s](after_annual.png) | Orra appears along the right edge |
| 52 | [5.50 s](before_system.png) | [11.50 s](after_system.png) | The star appears below Vela |

## Follow the flight

1. Launch the stock Spire from the vertical hall. Use guidance to reach
   orbit and pause at T+420 s. Press **M**. On the fitted orbit, click **AP**.
   Keep the pointer in the middle of the plot and scroll out.
2. Select [Vela system](skein.png), then [All worlds](all.png). The label
   on this button names the view you'll get next. Both planetary paths
   now fit in the plot. Right-drag from
   (595, 402) to (700, 477) to [tilt the map](tilt.png).
3. With no proposal open, choose **Orra**. Atlas opens on **Transfer**.
   Keep the 120 km capture altitude and zero earliest delay. Choose
   **Compare**. Wait for all 70 trials. Choose row five, column four.
   Check that **Transfer sense** reads **Prograde**, then choose
   **Show on atlas**.
4. The [three-burn estimate](route.png) needs 2,006.04 m/s. Spire has
   3,710.43 m/s available. The film shows days, hours and minutes.
   Choose **Show seconds** to check departure, correction and capture at
   T+1,944,841.28 s, T+6,522,761.03 s and T+10,915,369.57 s.
   Nothing has been scheduled or armed.
5. Press **Esc**. Check that the tilt, zoom, pan and AP pin match the view
   you left. **Fit** clears the pin and returns to the ship. The proposed
   burns are still available in Atlas.

## Reproduce the checks

```sh
python3 tools/check.py --suite map_worlds --phase-timeout 0
python3 tools/check.py --suite map_worlds --rendered --phase-timeout 0
```

The suite flies a fresh Spire and also checks label collisions, pointer
capture, cancellation, ground tracks, the edge of a planet and the
distance scale. The film uses a separate stock flight saved at T+366 s
and advanced 54 s. Both recordings start at tick 50,400 with the same
150,007.85 m high point predicted 445.91 s ahead.

Godot 4.7.2 rendered the full 1280 × 800 viewport. The visible pointer
and click rings show the input events sent to it. Playback uses 24 frames
per second. Only the search wait was shortened, by 118 processing frames
and two settling frames (39.284 s on this run). The clock and burn queue
stayed fixed even during that wait.

The trace numbers frames from zero. Each segment restarts its own count.
Compare its first 144 rows to see the matched wheel input and zoom. The
`pin_s` and rotation columns are sampled at the named checkpoints. The
map keeps these values while Atlas has its own inspection time. The
recording shows a proposed route, before rehearsal or execution.
