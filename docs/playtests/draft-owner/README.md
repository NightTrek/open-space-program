# Plan a burn while another pilot has control

Pause, pin a future point on the primary vehicle’s path and choose **Plan burn**. You can inspect a second option without switching off guidance or disturbing a burn in progress. The draft stays local until you submit it.

[Watch the 39.5-second comparison](paused_drafts.mp4) · [Captions](paused_drafts.vtt) · [SRT](paused_drafts.srt)

The silent clip compares three pairs of Spire flights. Manual control starts at 0:00, guided ascent at 0:04.25 and the armed schedule at 0:21.50. These are 18 scripted game stills with a separate title strip. Cuts omit the setup, waits and some inputs. The clock in the game is the flight time. The time in **Epoch** is the proposed burn time.

## Compare the map and the editor

Each link opens a full 1280 × 800 frame. The first column shows the original action at the same pin and flight time.

| Flight | Original action | Revised action | Unsaved draft | After editing |
|---|---|---|---|---|
| Guided at T+60 s | [Unavailable](ascent_before.png) | [Plan at AP](ascent_map.png) | [T+102.944 s](ascent_draft.png) | [Tangential 1.250](ascent_edit.png) |
| Armed at T+366 s | [Unavailable](armed_before.png) | [Plan at AP](armed_map.png) | [T+865.909 s](armed_draft.png) | [Normal 1.250](armed_edit.png) |

[Return to the saved burn](armed_restore.png) and check **Armed**, T+455 s and 30.00 m/s left. **Manual** in the planner describes a burn queue with no automatic burn running. Check the flight status on the map to see whether ascent guidance is still active.

## Fly the comparison

Start a fresh sandbox per row. In Assembly choose **Roll out** on the default **Spire** at Vela. Keep the primary selected. Skip Save and Restore.

### Reach the same pause

1. At T+0 choose **Plan departure H**. Keep 150 km and 90°. Click **Guide to orbit**, confirm **Vertical departure** and return with **Flight H** without pressing Play.
2. Open **Panel F3**. Replace the 10 beside **Advance** with the interval below. Click **Advance** once. Wait for completion, return with **F3** and check **Paused**. Release steering keys.
3. For the armed row only, press **N**. Set **Epoch** to `455` and **Tangential** to `30`. Press **Esc** after each field. Click **Add burn**, then **Arm schedule**. Check **Armed / 30.00 m/s left**. Press **Esc**.

| Flight | Advance | Map status | AP on the fitted map | Ordinary N | Proposed epoch |
|---|---:|---|---|---|---:|
| Manual control in orbit | 366 s | Orbit established | Right, +8m 19s | Blank, T+426 s | T+865.909 s |
| Guided ascent | 60 s | Gravity turn | Near top, +42.9 s | Blank, T+120 s | T+102.944 s |
| Waiting burn | 366 s | Burn / Armed | Right, +8m 19s | Burn 01, T+455 s | T+865.909 s |

The scripted runs used compact Guide and Pause before the first tick. Compact Guide starts 1× immediately. Using H avoids that race because Advance adds time to the current clock. In two additional flights on the original build, H reached the same AP epochs at 60 s and 366 s. Epochs in the table are rounded.

### Try both entries

- Press **M**. Click **AP** and check **APOAPSIS · PINNED**. The ascent forecast assumes immediate cutoff without drag. The orbital forecast omits the scheduled burn.
- Press **N**, check the ordinary row, then **Esc** without typing. Verify the same pin.
- The original build at `d774c996` offers **Plan burn** beside AP only in the manual row. The other two show **Plan unavailable** below. With this change, click **Plan burn** beside AP or **Plan burn · AP** below. Expect **New burn / draft**, the AP epoch, zero components and **Unapplied**. Check unchanged time and scheduled count.
- Type `1.250` in **Tangential** for an empty queue or **Normal** when armed. **Esc** leaves the field. Another **Esc** keeps the edit and returns to the map. Plan should be unavailable. Press **N** to recover `1.250`.
- With an empty queue, **Discard** restores the blank row. When armed, click the ruler tick labeled **Scheduled · T+455.00 s** on hover without dragging. Check **Update burn**. Press **Esc** and verify the same pin, time and map status.

Enter in a burn field submits. An accepted **Add burn** disarms a waiting sequence. **Save all** writes the workshop. Unapplied drafts stay local.

**Arm schedule** is a separate command. An accepted request hands control to guidance immediately, even while paused. It can end an unlocked docking approach or switch off aircraft or attitude control. A locked pair refuses the request. The burn still waits for its scheduled time.

## Verify the result

The starting point is [d774c996](https://github.com/NightTrek/open-space-program/commit/d774c996c9197249286d74df5f3c7a0790cd4ff3). Run these from the repository root with Godot 4.7.2 stable `ed1daf0bf` and Python 3. The captures used Debian 13, X11 and OpenGL Compatibility with scripted viewport input.

```sh
python3 -B tools/check.py --suite draft_owner --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite map_burn --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite draft_owner --rendered --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite map_burn --rendered --phase-timeout 0 --jobs 1
```

Expect 56 checks in **draft_owner** in each mode and 338 headless or 340 rendered in **map_burn**. The tests compare the saved queue, workshop state, clock, control owner and the values in the editor. They also exercise held steering, a detached stage, an expired pin and a pending edit on a different vehicle. Separate capture runs produced the clip and stills.

In a separate paused run at T+480.5 s, the first engine was firing with 11.61 m/s left. Opening, editing and cancelling a draft for T+490.147 s kept that burn, the T+500 s command, fuel and delivered impulse unchanged. This checked a draft while paused. It did not apply a change during firing.

In another check we opened a draft at T+366 s with a burn waiting, then repeated the experiment in a separate flight at T+455.5 s while the engine was firing. We left each draft without submitting it and advanced to T+490 s. Both runs matched the original flight at tick 58,800, including the workshop and queue. The engine started at T+455 s, cut off at T+460.867 s and used 38.154 kg to deliver 30.000 m/s.
