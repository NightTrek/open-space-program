# Keep the selected burn time

Pause in orbit and press **N** for the [burn planner](../../14-maneuvers.md).
Leave the schedule unarmed. The examples show Aurora at T+0 with Quay nearby.

1. Pick a point on the flight path. Drag the green **P+** handle outwards
   to add tangential velocity. Click **Epoch**, then click **Add burn**
   without typing. The burn should keep the time of the point you picked.
2. Select that burn, change **Normal** and choose **Update burn**. Check that
   the time and the burn’s position in the schedule stay the same. **Undo**
   restores the saved components.
3. Select the same burn twice. Focus **Epoch**, then try **Ctrl+Z** and
   **Ctrl+Shift+Z**. When both entries in the field's history are the
   same, the planner should keep the burn marked **Scheduled**.
4. Select all the text in **Epoch** and retype it. This asks for the
   displayed decimal, which can differ from the original time. Enter an
   incomplete time such as `1e-` and drag **P+**. The incomplete entry
   should stay visible and **Update burn** should leave the schedule alone.

![The Burn page shows a green P+ handle and a draft with about 15 m/s tangential velocity. Epoch reads 29.624355743814 seconds and the schedule is empty.](maneuver_epoch_draft.png)

## Check a small positive time

Start with an empty schedule at T+0. Enter `2e-13` seconds in **Epoch**,
`1.25` m/s in **Outward** and choose **Add burn**. The picker and **First
scheduled** show `0 < T < 0.005 s`. Hover over the item in the open picker
for its time. The **Epoch** field also shows the value. At `0.005` seconds
both compact captions round to `T+0.01 s`.

![A scheduled burn with Epoch 2e-13 and Outward 1.25 m/s. Both compact time captions indicate a positive value below 0.005 seconds.](maneuver_epoch_tiny.png)

## Check the stored numbers

The pictures show the planner area at its native 1280 × 724 resolution.
The test checks the underlying numbers separately. It gives the editor
a time of `4169257421529061 / 140737488355328` seconds, drags **P+** by
15 pixels and clicks **Add burn**. At `bf55eb5` the first failure was
`BURNUI.epoch.drag_field`. The schedule stored `29.62435574381400016364`
seconds instead of `29.62435574381360225971`. Both give the
same trigger tick (3555 at 120 Hz). The test also restores two burns
that display the same decimal and checks their order after a velocity edit.

Run from the project root with Godot 4.7.2. The rendered run needs a
display. The original editor failed 52 of the 110 headless checks. The
updated editor passed 110 headless and 114 rendered checks.

```sh
python3 -B tools/check.py --suite planner_epoch --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite planner_epoch --rendered --phase-timeout 0 --jobs 1
```
