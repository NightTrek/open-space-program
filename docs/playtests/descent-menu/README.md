# Choose a descent rehearsal

The underline shows which mode **Rehearse** will use. The amber outline follows keyboard focus. A mark stays on the map when you switch modes.

## Check the choice on Vela

1. Roll out Spire in a fresh sandbox. Press **L** and choose **Mark here → Free site**. Press **Tab**. Focus should move to **Aim at site** while the underline stays under **Free site**.
2. Press **Enter** twice. The underline should move once and stay under **Aim at site**. Hover over **Rehearse**. The hint should explain that the planner adjusts the release burn toward the mark. Hover over **Aim at site** to check that the release time stays fixed.
3. Choose **Free site**. Hover over **Rehearse** again. The mark now serves only to measure the miss. Check that the clock still reads zero.
4. Press **L** to return to flight. Choose **Guide to orbit**, pause and advance 420 seconds. Reopen **Descent**. Vela has an atmosphere even where the local air density is zero. Look for the warning about drag and the airless world requirement.
5. **Rehearse** should look like a secondary button and still respond. Clear the mark, choose **Aim at site** and press **Rehearse**. The page should ask for a landing site. Choose **Mark here** and try again. The planner should explain why it needs an airless surface.

![Paused Spire on Vela with a marked site. Aim at site has an underline inside the keyboard focus outline.](aim.png)

## Try a short flight on Skein

1. Start fresh with Spire. Choose **Site → Skein → Roll out**. While paused, activate **Stage**, choose **Full**, advance `0.75` seconds, choose **Cut** and advance another `9` seconds.
2. Press **L**. Hover over the locked **Drop in** field. Its retained `30` seconds apply to orbital release. This flight already has an approach.
3. Choose **Mark here → Aim at site → Rehearse**. The planner should ask for an orbit clear of the surface. Switch to **Free site** and choose the highlighted **Rehearse** button.
4. Look for **1 burn** and **Trial** beside the predicted coordinates. Choose **Use burns** to load a **Draft**. Choose **Arm** to see **Armed**. The mode controls should lock with the underline still visible. Choose **Manual control** before advancing. The clock should still read 9.75 seconds.

To inspect **Cancel** by hand, start a longer rehearsal from [orbit around Skein](../../18-landing.md). Cancel while the copy is flying. Check that the mark and flight remain in place. **Cancel burns** is a separate command for the live schedule.

![One burn armed over Skein. The Free site underline remains visible on the locked button.](armed.png)

## Automated checks

Run from the project root with Godot 4.7.2. The rendered run needs a display at 1280 × 800 or larger.

```sh
python3 tools/check.py --suite descent_menu --phase-timeout 0
python3 tools/check.py --suite descent_menu --rendered --phase-timeout 0
python3 tools/check.py --suite descent_controls --phase-timeout 0
python3 tools/check.py --suite descent_pages --phase-timeout 0
python3 tools/check.py --suite locked_values --phase-timeout 0
python3 tools/check.py --suite descent_day --phase-timeout 0
```

The [menu test](../../../tests/descent/descent_menu.gd) clicks **Rehearse** and **Cancel** in one input batch on the short flight. This lets it inspect the Cancel action before the page collects the result. It compares flight snapshots and checks the buttons’ accessible names, pressed states and descriptions.

On Linux, the final headless run passed all 56 menu checks, 33 control checks, 24 page checks and 33 locked-field checks. One locked-field run timed out during the Godot version check before any cases ran. The same suite passed with the executable’s full path.

The rendered menu run passed 61 checks including five native 1280 × 800 captures. Two of those frames appear above.

The longer `descent_day` journey passed all 114 checks before the two final presentation changes to the Rehearse button’s emphasis and the singular burn label.

The walkthroughs above are for manual review. The tests send viewport events. A physical keyboard and a screen reader still need a human pass.
