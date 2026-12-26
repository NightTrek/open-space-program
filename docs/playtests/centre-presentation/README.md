# Flight centre playtest

Start a fresh workshop with `godot --path .` in a test profile. **Save all** writes to that profile’s checkpoint.

1. Press **F1** from Spire in the **Vertical bay**. Look for Oriel, Spire with 7 parts and Swift with 17. With zero flights, **Open bearing** and **Resume flight** are dimmed. A single prompt explains how to start a flight.
2. Follow the amber focus outline. **Tab** moves from **Vertical bay** to **Aircraft bay**, then **Back**, then the vertical bay again. **Shift+Tab** reverses the order. Both directions skip the disabled actions.
3. Press **F1** to return to Assembly. Rename Spire to Caldera. Press **F1** to check the new name in the preview and **F1** again to return to the same draft.
4. Choose **Save design** to file Caldera for this session. Open **Library**, check that Caldera is listed, then press **Escape**. Use **Save all** in the top bar to write both bays and all flights to disk.
5. Choose **Roll out**, then press **F1**. The previews shrink to make room for **Live fleet**. The clock is paused and **Resume flight** has focus. Press **Tab** until **Aircraft bay** has focus, then **Enter** to open Swift. Choose **Roll out** again and note Swift’s flight number.
6. Press **F1** and click Caldera’s row. Check its mass and propellant, then choose **Back**. Swift’s flight number should still appear in the top bar. Reopen the centre, select Caldera and choose **Resume flight** to switch to its paused deck. **Restore** would replace the live session with the saved workshop.

![Oriel beside Spire and Swift with focus on the Vertical bay and no flights in progress](centre.png)

This unedited 1280 × 800 screenshot comes from the combined preview of #84, #86, #95 and #97/#98 with #103 at `97b7be5`. The follow-up `ac85549` clarified the **New rocket** and **New plane** tooltips and accessible descriptions. The artwork and layout shown here are unchanged.

## Automated checks

Run these headless suites from the repository root with Godot 4.7.2 stable.

```sh
python3 tools/check.py --suite centre_presentation --phase-timeout 0
python3 tools/check.py --suite centre_input --phase-timeout 0
python3 tools/check.py --suite centre_return --phase-timeout 0
python3 tools/check.py --suite centre_roster --phase-timeout 0
python3 tools/check.py --suite centre_titles --phase-timeout 0
python3 tools/check.py --suite centre_day --phase-timeout 0
```

With a display, capture the bay previews, long titles and live roster.

```sh
python3 tools/check.py --rendered --suite centre_presentation --phase-timeout 0
python3 tools/check.py --rendered --suite centre_day --phase-timeout 0
```
