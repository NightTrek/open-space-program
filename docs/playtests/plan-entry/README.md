# Plan burn opens a draft

At T+366 s, Spire is parked over Vela. Select the next apoapsis and choose **Plan burn**. The planner should show **New burn / draft** and **0 scheduled**. Wait for the controls to appear and choose **Add burn** to put it on the schedule.

![Map with the AP pin and Plan burn on the right at T+00:06:06](map.png)

| After two rapid clicks | Original | Revised |
| --- | --- | --- |
| First view of the planner | [Burn 01](before_planner.png) | [New burn / draft](after_planner.png) |
| Button | Update burn | Add burn |
| Δv | 0.000 m/s · Scheduled | 0.000 m/s · Unapplied |
| Scheduled / flown | 1 / 0 | 0 / 0 |
| Undo entries / next ID | 1 / 2 | 0 / 1 |

The clock, manual pilot and solved epoch **T+865.908763 s** agree. Neither run fired an engine. The map PNG was byte-identical on both runs.

## Reproduce at 1280 × 800

1. Roll out **Spire** on Vela. Press **F3**, then **H**. Choose **Guide to orbit** at 150 km and 90°. Check **Paused**, set the interval to `366` and choose **Advance s** once. At **Orbit established**, press Escape and return to the compact controls with **F3**.
2. Open **N** once, press Escape, then open **M**. Pin **AP**. Drag the map from (590, 260) to (520, 370).
3. Click **Plan burn** at (902, 435), just inside the left edge. Move two pixels left to (900, 435) and click again. The second press falls outside Plan and inside the incoming **Add burn**. The bug requires the press before the new page draws. Use the replay below for exact timing.
4. In a fresh run, hold the second press through the first draw and release. The schedule should still be empty. A fresh press and release over the visible Add button must add exactly one burn. Choose **Undo** to remove it.

## Repeatable checks

```sh
python3 -B tools/check.py --suite plan_entry --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite plan_entry --rendered --phase-timeout 0 --jobs 1
```

These are unmodified Godot 4.7.2 software renders on Linux. On [84988587](https://github.com/NightTrek/open-space-program/tree/84988587ac471527ca4cbc30e1a1286089469d23) with just the two test files, the first failure was `PROGRAM.plan_entry.plain.capture`. Add had already accepted the second press. Headless went from 68/83 to 83/83, rendered from 72/87 to 87/87, with the same expectations.

The registered replay sends Guide and Pause at tick zero, then checks tick 43,920. It measures the two buttons and records when Add draws, which button events and planner requests arrive, and whether the workshop changes. It covers ordinary and double-click input, a held second press, the original position and deliberate clicks after drawing. It also closes the planner before the first draw, opens it with N and checks keyboard and controller navigation. A separate run used the paused H route above and matched all 83 headless checks.

## A second click over the forecast

A second click can also land on the previous orbit curve. The live schedule stays empty in that case, so check the draft time too. A separate replay opened Plan by click and by Enter. It put a curve point at (770, 436) before opening the planner.

| Second press | On the original build | On the revision |
| --- | --- | --- |
| Before the first draw | Replaced AP with T+2444.647 s | Kept AP at T+865.908763 s |
| With the path visible | Selected T+2444.647 s | Selected T+2444.647 s |

The registered plot case checks the path, pointer hover, capture and actual draft. A mouse move must still identify the nearby point. A fresh click on the visible path must still select it.

A separate X11 replay supplied the final pointer gesture with XTest. The original delivered one Add command before the first draw. The revised run delivered none. The boundary here is Godot's draw signal. This test does not measure physical monitor latency.

M50-109 · [#323](https://github.com/NightTrek/open-space-program/issues/323) · AI-assisted by Rowan Vale (Codex).
