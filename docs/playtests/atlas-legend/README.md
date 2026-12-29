# Is the amber path on my schedule?

Read the lower right corner of **Orbital atlas**. **Proposal** means the amber path comes from the transfer you are reviewing. **Schedule** means it comes from the burns already on the vehicle. Check the burn planner for arming status. A draft schedule can draw an amber path while the clock is paused and the controller is idle.

| At T+420 s | Original | Updated |
| --- | --- | --- |
| Estimate two burns to Skein | [Plan](estimate_before.png) | [Proposal](estimate_after.png) |
| Adopt both burns and reopen the atlas | [Plan](saved_before.png) | [Schedule](saved_after.png) |
| Inspect three burns to Orra | [Plan](orra_before.png) | [Proposal](orra_after.png) |

These are full 1280 × 800 Godot captures. The original uses the game code from [9bf71fce](https://github.com/NightTrek/open-space-program/commit/9bf71fce21f84d587ce1466ecc912c1b8949306b). Both builds used the same scripted inputs. Only pixels in the amber word changed in each pair. The saved Skein view also shows a [known event overlap](https://github.com/NightTrek/open-space-program/issues/365) in both builds. Use **Inspect event** to select **Closest** there.

## See both keys on one flight

1. Roll out Spire from a fresh sandbox. Press **F3**, choose **Guide to orbit** for 150 km and pause. Advance to T+420 s. The regression pauses at T+0 before advancing exactly 420 seconds.
2. For the three-column view, roll out a second Spire from **Assembly**, then use **Flights** to return to the first one. Open **Map** and **Open atlas**. The purple **Flights** key belongs to the other vehicle.
3. On **Transfer**, find a transfer window to Skein. The amber key reads **Proposal**. Start a rehearsal and cancel it. The estimate remains a proposal. Finish a rehearsal, then review the burns.
4. Choose **Use both burns**. Leave the schedule unarmed. Press **Escape** and reopen the atlas. The two burns now supply the **Schedule** path.
5. Choose Orra and find another window. **Proposal** returns while the two Skein burns stay on the schedule. Change **Earliest delay** to `1` and press **Enter**. The offer clears and **Schedule** returns.

The Orra images show a separate single-flight run from the same parking orbit. The inspection pin reads +124.85 days while the range clock still reads 00:07:00. This is a forecast. In a separate input check after those captures, advancing five seconds cleared the offer. Spire remained at Vela with no scheduled burns.

## Repeat the regression

The [legend test](../../../tests/astrodynamics/atlas_legend.gd) checks the path source, schedule, clock, flight, commands and accessible description. With a display it also records three frames and checks the swatches and text against the font at game size. The description check reads the control property. It does not test a screen reader.

```sh
python3 tools/check.py --suite atlas_legend --phase-timeout 0 --jobs 1
python3 tools/check.py --suite atlas_legend --rendered --phase-timeout 0 --jobs 1
```
