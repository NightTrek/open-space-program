# Fix a Runway setting

Open **Aircraft bay**, roll out **Swift** and press **R**. Leave the flight paused. The first field that blocks **Engage** or **Apply** gets a **!** beside its label. The note along the bottom names the field and gives the rule. If more than one value is invalid, the note moves to the next one as you make corrections.

## Correct the speed

1. Choose **Cruise**. Set **Cruise course** to `135`, **Bank** to `-28` and **Cruise speed** to `bad`. Click between fields to avoid submitting the edits.
2. Choose **Approach** and open **Details**. Press **Tab** to reach **Play** and **Shift+Tab** to return to **Summary**. Look for its amber focus ring. Compare the [earlier warning](../runway-menu/draft.png) with the [speed correction](runway_error_speed.png). **Cruise speed** needs a finite number above 0 m/s.
3. Try **Engage approach**. Swift stays in manual control. Choose **Edit field**. The speed editor selects `bad`. Type `65`. The engine warning returns because the jet is still unlit.

## Unlock the course with the keyboard

1. Choose **Cruise**, type `bad` in **Cruise course** and choose **Circuit**. The course locks. Choose **Approach**. The invalid value still blocks the whole draft.
2. Try **Engage approach**. Press **Tab** until [Open Cruise has focus](runway_error_locked.png), then press **Enter**. The page switches to the Cruise draft and selects the bad course. The pilot retains the current instructions.
3. Type `135`. Check [the corrected course](runway_error_recovered.png). Focus stays on the editor, the bank still reads −28° and the clock stays at zero. Press **Esc** to leave the field. Use **Engage cruise** only when you want to hand over control.

## Check the distinction between an error and an advisory

The [flight director](../../../core/aeronautics/course.gd) accepts any finite altitude, course and bank. Both speeds must be positive. Descent must be above 0° and below 90°. Staging remains a separate command. With Swift’s jet lit, 30 m/s is a valid cruise speed even though the trim estimate fails. The pilot can still engage. A missing runway position or bearing has its own explanation.

## Reproduce

The initial checks on `f0c786d` passed 3 of 6 cases. `PROGRAM.errors.speed` failed first. The two locked-course cases failed with the same generic warning. The draft, pilot and clock stayed intact.

The first rendered run passed 53 of 54 checks. Clicking **Details** gave the button focus, but the keyboard ring was absent. The test now checks the pointer focus and the round trip through **Play** before measuring the same amber stroke.

Godot 4.7.2 passed all 51 headless and 57 rendered checks. At 1280 × 800, each capture showed the amber keyboard ring on the intended control. Bounds below give the left edge, top edge, width and height in pixels.

| View | Focus | Focus bounds | Error marker bounds |
| --- | --- | --- | --- |
| Invalid speed | Summary | 1124, 153, 125, 35 | 15, 276, 14, 34 |
| Locked course | Open Cruise | 1134, 750, 115, 27 | 15, 318, 14, 34 |
| Corrected course | Cruise course | 141, 318, 95, 34 | Hidden |

The correction occupies its own row from x 28 through 1128. Both messages fit beside the action starting at x 1134. The tests use pointer and keyboard events in the game viewport and check accessibility metadata. Physical keyboard and screen reader use remain unverified.

All 63 Runway menu, 48 Runway display, 76 aircraft UI and 33 locked value checks passed unchanged. Two earlier attempts at the last suite timed out during the engine version check before any cases ran.

Run from the project root. The rendered pass requires a display.

```sh
python3 tools/check.py --suite runway_errors --phase-timeout 0
python3 tools/check.py --suite runway_errors --rendered --phase-timeout 0
python3 tools/check.py --suite runway_menu --phase-timeout 0
python3 tools/check.py --suite runway_display --phase-timeout 0
python3 tools/check.py --suite aeronautics_ui --phase-timeout 0
python3 tools/check.py --suite locked_values --phase-timeout 0
```
