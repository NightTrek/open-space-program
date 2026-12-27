# Read locked numbers

Start a fresh sandbox at 1280 × 800. The locked numbers should look lighter than the dark field and slightly dimmer than editable values. On macOS use Command in place of Ctrl.

## First assembly

1. With **Cask** selected on Spire, choose **Library → Assemblies → Save branch**. Return with **Assembly** and choose **New rocket**.
2. Open **Library → Assemblies** again and choose **Place in bay**. **Gap** should read `0` m and **Twist** should read `0`°. The first assembly has no host to offset it from.
3. Click each number, press **Ctrl+A** and type `7`. Check the amber focus outline. Both values should stay at zero and the branch should remain a preview. Choose **Cancel**.

## Runway

1. Choose **Library → Swift → Roll out**. Press **R** for **Runway** and choose **Circuit**. Leave time paused.
2. **Cruise course** should read `90`. Click the number, press **Ctrl+A** and type `7`. The number should stay at `90`.
3. Choose **Cruise** and select the number again. Look for dark text on a yellow-green selection and the amber outline. Type `135` and click **Circuit**. Avoid pressing **Enter**, which submits the settings to the pilot.
4. Repeat the typing check. The locked course should stay at `135`. Choose **Cruise** to see the same value become editable. The clock should still read zero.

![Swift paused in Circuit on the Runway page. The locked Cruise course reads 90° between the brighter Cruise speed and Bank values.](circuit.png)

## Verification

Run from the project root using Godot 4.7.2. The rendered check needs a display.

```sh
python3 tools/check.py --suite locked_values --phase-timeout 0
python3 tools/check.py --suite locked_values --rendered --phase-timeout 0
python3 tools/check.py --suite selected_text --phase-timeout 0
python3 tools/check.py --suite runway_display --phase-timeout 0
python3 tools/check.py --suite mount_input --phase-timeout 0
python3 tools/check.py --suite aeronautics_ui --phase-timeout 0
```

The test compares workshop and flight snapshots across typing attempts. The rendered check samples the unselected digits before focus and requires at least four interior pixels per number to reach 4.5:1 against the field. A separate capture checks the selected course in Cruise.

## Measurements

Before the change, 29 of 33 headless checks and 34 of 41 rendered checks passed. Gap, Twist and the course at both 90° and 135° failed the contrast check. The rendered run also found no pixels reaching 4.5:1 in either zero or in the 90° course.

All 33 headless and 41 rendered checks now pass. In all three sampled numbers, the brightest digit interiors changed from `#7b7c7d` to `#c2cbd1` on `#16191b`, raising contrast from 4.22:1 to 10.73:1. In the native capture above, the editable speed and bank values still measure 16.15:1. The selected course in Cruise stayed at 10.23:1.
