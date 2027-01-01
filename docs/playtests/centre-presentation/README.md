# Flight centre playtest

Start a fresh workshop with `godot --path .` in a test profile. Stay paused. From the assembly floor, press **F2** to open **Engineering**. Keep it open for the first four steps.

1. Press **F1** from Spire in the **Vertical bay**. Look for Oriel, Spire with 7 parts and Swift with 17. With no flights, **Open bearing** and **Resume flight** are dimmed. The prompt explains both ways to launch.
2. Follow the amber outline with **Tab**. **Vertical bay** → **Aircraft bay** → **Back** → **Launch from Vela…** → **Vertical bay**. **Shift+Tab** reverses the order. Both directions skip disabled actions. From Vertical bay, press **Shift+Tab** once to focus Launch. **Right** moves to Back and **Left** returns to Launch. Try the same two moves with the D-pad. Leave Launch unpressed. If you open its chooser, press **Escape** to dismiss it.
3. Press **F1** to return to Assembly. Replace Spire with Caldera in **Vehicle name**. Press **F1** to check the new name in the preview, then **F1** again to return to the draft.
4. Choose **Save design** to file Caldera for this session. Find it in **Library** under **My designs** without opening it. Press **Escape**. Use **Save all** once to write both bays and all flights to disk. Look for **Workshop saved**.
5. Choose **Roll out**. Leave **Guide to 150 km 1×** idle on the pad. Press **F1**. The previews shrink to make room for **Live fleet**. From **Resume flight**, press **Tab** five times to reach **Aircraft bay**, then **Enter** to open Swift. Choose **Roll out** again and note Swift’s flight number.
6. Press **F1** and click Caldera’s row. Check its mass and propellant, then choose **Back**. Swift’s number should still appear in the top bar. Reopen the centre, select Caldera and choose **Resume flight** to switch to its paused deck. **Restore** would replace both flights with the workshop saved in step 4.

![Oriel beside Spire and Swift, with Vertical bay focused and Launch from Vela… beside Back](centre.png)

In this 1280 × 800 view, **At bench** marks the open design. The amber outline shows where **Enter** will act.

## Check the shared header

Look for **Save all** beside **Restore** in Engineering and Flight centre. In flight, press **F3** to show the same strip and **F3** again to return. Hover over **Save all**, then move away. Its plain background should return. In Engineering and the detailed flight panel, use **Tab** to check the amber focus ring. In the centre, Tab stays among the menu actions. **Space** activates a focused header command. Save only in step 4.

## Automated checks

Run these headless suites from the repository root with Godot 4.7.2 stable.

```sh
python3 tools/check.py --suite centre_presentation --phase-timeout 0
python3 tools/check.py --suite centre_input --phase-timeout 0
python3 tools/check.py --suite header_arrows --phase-timeout 0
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

AI assistance was used for the walkthrough and the capture script. The image is an unedited game capture.
