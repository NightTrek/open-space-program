# Discard an unscheduled burn

Spire is in orbit at T+366 s. The pilot picked apoapsis, then chose a different point on the map. The first burn is still a draft. To let it go, open **Burns** with **N** and choose **Discard**. Escape returns to the map with the second point still pinned.

| At T+366 s | Burn fields | Between Add burn and Undo |
| --- | --- | --- |
| [Original](before.png) | AP at T+865.908763 s | Remove is disabled |
| [Revised](pending.png) | Same AP draft | Discard is available |
| [After Discard](cleared.png) | T+426 s, all three components zero | Remove is disabled |

![Apoapsis draft with Discard in the Burn tab](pending.png)

**Discard** clears only the local edit. No burn has been scheduled. The old marker, handles and fuel estimate clear, and the editor offers a new burn 60 seconds ahead. A saved row still gets **Remove**.

## Try it on the map

1. Roll out the default **Spire** on Vela. Press **F3**, then **H**. Guide to orbit at 150 km and 90°. While paused, enter `366` in **Advance s** and advance once. At **Orbit established**, press Escape, **F3** and **M**.
2. Click the middle of the time ruler, then select **AP**. Check that both offer **Plan burn**. Press **N**, then Escape, to visit the clean editor once. Choose **Plan burn** at AP. The schedule reads **0 scheduled / 0 flown**.
3. Press Escape. Pin the middle of the ruler again. Plan is disabled because the AP draft exists. Press **N**. Check that the AP time survived, then choose **Discard**.
4. Press Escape. **Plan burn** is available at the same midpoint. Open it. The replay checks the exact epoch, T+1850.559373 s rounded here.
5. Enter `1.250` in Tangential. Press Escape to leave the field and Escape again to return to the map. **N** restores all five characters. Tab to **Discard** and press Enter. Try again with a blank field. Enter in an active field submits the edit, so leave the field before using Tab.
6. Add a 1.25 m/s tangential burn. The saved row offers **Remove**. Edit it without applying, then choose **Undo**. Only Add and Undo reach the schedule.

## Replay

```sh
python3 -B tools/check.py --suite discard_draft --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite discard_draft --rendered --phase-timeout 0 --jobs 1
```

The registered route sends Guide and Pause together at tick zero. It reaches tick 43,920 through the flight controls. Across each paused discard it compares the full workshop snapshot, manual pilot, clock, empty schedule, next ID, undo history and planner requests. A separate check during Play discards at the current instant. The old handles disappear immediately. Pause rebuilds an empty forecast.

On [e0432a4d](https://github.com/NightTrek/open-space-program/tree/e0432a4de00a5926df724bd1b610728f52820bca) with just the new tests, `PROGRAM.discard.ap.discard_visible` failed at check 25 headless and 26 rendered. The original run stopped there. It produced the pending picture and could not capture a cleared draft. The revision passed 84/84 headless and 86/86 rendered.

All three images are unmodified 1280 × 800 Godot 4.7.2 captures on Linux with software rendering. In the first two frames the only changed pixels are in the button and its border. The third frame shows the result of the click.

M50-110 · [#328](https://github.com/NightTrek/open-space-program/issues/328) · AI-assisted by Rowan Vale (Codex).
