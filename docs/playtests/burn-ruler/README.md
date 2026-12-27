# Move a burn twice, then restore it

Open **Burns** or press **N** on a paused [orbital flight](../../14-maneuvers.md).
Leave the schedule unarmed. Set **Forecast duration** to `800` seconds so
each horizontal pixel on the timeline spans one second at 1280 × 800.

The pictures show the planner in the Aurora test flight at T+0. On your
own flight, add your current vessel time to the example epochs. At T+420
on Spire the first example starts at T+480.

## Move a scheduled burn

1. Set **Epoch** to `60`. Enter `12.125` tangential, `-2.375` outward and
   `0.8125` normal, in m/s. Choose **Add burn**.
2. Drag the filled tick to T+300. Change the three components to
   `-6.123046875`, `3.4560546875` and `-0.0068359375`. The forecast
   follows your edit. The schedule still lists T+60.
3. Hover over the hollow diamond. **Restore saved burn** identifies
   the original time. Click the filled tick at T+300 and drag it again
   to T+400. All three fields should keep their signs and values.
4. **Update burn** would save the edit. For this exercise click the
   diamond. The epoch should return to T+60 and the three fields should
   recover the saved components.

![The original burn has a hollow diamond at T+60. A filled amber tick at T+300 marks the unapplied edit.](maneuver_ruler_moved.png)

## Move a new draft

Click empty space at T+500 and enter the same three signed values.
Drag the new tick to T+700, click it, then drag to T+600. The planner
still offers **Add burn**. Press **Enter** in the epoch field to add it.

![An unscheduled burn at T+600 and the existing saved burn at T+60. The fields keep their signed components.](maneuver_ruler_draft.png)

A tick responds less than 10 pixels to either side of its centre.
A left drag changes time after more than 2 horizontal pixels. The
nearest marker wins. At equal distance the current edit wins, then the
restore diamond, then the first scheduled burn. Use the schedule list
to reach a saved burn underneath another marker. Times outside the
forecast have no ruler target. Hover captions hide any scale labels they
overlap. Move the pointer off the timeline to see all five labels again.

## Inspect a transfer

Use a flight with a companion in the same gravity field. The test adds
a third burn at T+805, just outside the current forecast, then leaves a
change to the second burn pending at T+640.

In **Target**, choose the companion and **Plot transfer**. The example
uses Quay, a T+60 departure and a 610 s flight. A saved burn at T+60
lies under the departure tick. Click that tick, then drag the arrival
tick. The offer should stay open and the saved schedule should be
unchanged. Choose **Use both burns** only when ready to replace the
schedule. Clicking empty ruler space closes the offer and starts a draft.

![The read-only departure tick at T+60 and arrival tick at T+670 remain on the Target page.](maneuver_ruler_offer.png)

## Reproduce the checks

Run from the project root with Godot 4.7.2. The rendered check needs a
display. It saves the planner area at its native 1280 × 724 size. The
three images are the unchanged outputs for `BURNUI.png.ruler_moved`,
`BURNUI.png.ruler_draft` and `BURNUI.png.ruler_offer`.

```sh
python3 tools/check.py --suite burn_ruler
python3 tools/check.py --suite burn_ruler --rendered
python3 tools/check.py --suite maneuver_ui
```
