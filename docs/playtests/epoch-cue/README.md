# When the clock passes an untouched burn

If **Epoch** is earlier than the clock at the top of **Burn planner**, choose **+ New burn** for a draft 60 seconds ahead. You can also enter your own time. **Add burn** still schedules the displayed draft. An armed schedule can attempt a past burn when time advances.

## Try it with Courier

1. Open the Courier example, save the design and fly. Choose **Guide to orbit** at 150 km, pause, then advance 420 seconds.
2. Open **Burns** with **N**. Leave the schedule empty and the suggested T+480 s alone.
3. Set **Step** to 120 s and choose **Advance**. The clock now reads T+540 s. Look below the time ruler. Epoch still reads 480.0.
4. Choose **+ New burn**. Check for 600.0 and **0 scheduled**. Nothing has fired.

| [Earlier hint](before.png) | [New hint](after.png) |
| --- | --- |
| ![At T+540 the old hint explains how to drag a burn even though the draft says 480.0](before.png) | ![At the same tick the hint says the epoch has passed and offers a future time](after.png) |

[See the fresh draft at T+600](fresh.png). The test also pauses and repairs a forecast duration before making that choice. The flight stays at T+540 throughout those edits.

## Repeat the checks

The [regression](../../../tests/maneuvers/epoch_cue.gd) checks equality and half a simulation tick later, when the rounded display can still look the same. It also checks a deliberately entered past epoch, a firing engine and a completed schedule. It reads the visible hint and tooltip text property. Hover and screen reader output are outside this check.

```sh
python3 tools/check.py --suite epoch_cue --phase-timeout 0 --jobs 1
python3 tools/check.py --suite epoch_cue --rendered --phase-timeout 0 --jobs 1
```

These are 1280 × 800 Godot captures from [9d931750](https://github.com/NightTrek/open-space-program/commit/9d9317503e4cf6073ff54f937a63f3385d04980d) and the revised planner. Only the line under the ruler changed in the T+540 pair. The fresh draft image matched byte for byte.
