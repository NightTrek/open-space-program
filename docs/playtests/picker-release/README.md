# Open a burn planner list without choosing a row

[M50-151 · #418](https://github.com/NightTrek/open-space-program/issues/418) · Godot 4.7.2 · 1280 × 800

A tall list can cover the button that opened it. Hold the mouse down for half a second and release in place. The old layout treats the release as a choice. In the new layout the button stays outside the list, so the player can read the options before choosing.

## Hold and release

The frames below show the same mouse-down before release. Open any image for the full frame. Coordinates are in game pixels from the top left. The selections in the table come from the two input events and the planner state after release.

| Button and pointer | What happened before | What stays selected now |
| --- | --- | --- |
| Results at (1071, 224) | Receipt 9 replaced the live result | Live result 96 at T+23.75 s |
| Schedule at (1008, 234) | Burn 01 replaced Burn 02 and lost an edit | Burn 02 at T+180 s with an unapplied 7 m/s tangential change |
| Companion at (951, 224) | Flight 04 replaced 01 | Flight 01 |
| Companion with a transfer at (951, 224) | Flight 05 replaced 02 and cleared both proposed burns | Beacon House, flight 02, and both burns at 75.5 s and 195.5 s |

### Keep the editable values in view

| Before | After |
| --- | --- |
| ![Schedule covers the lower edge of Burn 02](schedule-before.png) | ![All 22 burns beside the editable Burn 02](schedule-after.png) |
| ![Results cover the live result button](results-before.png) | ![The 96 results scroll alongside the live reading](results-after.png) |
| ![Companions cover the selected flight](companion-before.png) | ![The selected flight is visible next to 26 choices](companion-after.png) |

### When neither side fits

One unselected flight has a name of 72 W characters. The entire menu is 1110 pixels wide. It now opens below the button with a scrollbar. The last flight remains reachable with Up from the first row. Enter deliberately changes the target to flight 27 and retires the old solution.

| Before | After |
| --- | --- |
| ![The wide list covers Beacon House and the planner tabs](transfer-before.png) | ![Beacon House stays visible above the scrolling list](transfer-after.png) |

## Replay

Use a fresh profile per run. Run the following in the PR checkout. For the control, copy only the two new test files into a separate checkout at `d5a30811a3afb2617327a9828fb00c1cd75302a5` and run the same commands there.

```sh
python3 tools/check.py --suite picker_release --jobs 1 --phase-timeout 0
python3 tools/check.py --suite picker_release --jobs 1 --phase-timeout 0 --rendered
```

The fixture builds the history by executing 95 zero-impulse orders and leaving one live. It also opens 3 results, 21 scheduled burns and 3 companions as short-list controls. It sends viewport input to the real desk and checks that the popup received the release. Escape must return focus to the opener. Reopening, moving the highlight and pressing Enter must select exactly once. The session, schedule and command signals are checked separately from the draft.

| Mode | Unchanged controls | With placement fix |
| --- | --- | --- |
| Headless | 99 of 113 | 113 of 113 |
| X11, including four captures | 103 of 117 | 117 of 117 |

The first failure in each control was `BURNUI.picker_results_96.placement`. All 14 failures in each mode came from the four tall lists. The short lists and the Escape and Enter controls passed on both versions. These runs use Godot’s embedded popups. A string wider than the viewport can still clip on screen. The fix changes placement and scrolling, without shortening the stored name or reducing the number of choices.
