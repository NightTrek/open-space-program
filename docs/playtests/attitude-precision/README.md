# Read a scaled Attitude value

The Attitude panel abbreviates large readings with an SI prefix. **Inspect** shows the axis, quantity, sign and value in base units to the same hundredth as the mouse tooltip. It appears beside **Rotation** when **Torque & actuators** is open and a visible reading uses a prefix.

## Try Plover’s yaw request

1. Start a fresh sandbox, roll out **Spire** and stay paused. Press **T**, open **Torque & actuators** and press **Tab**. With no scaled numbers, focus moves to **Play**. Press **Shift+Tab**, **Enter** and **T** to fold the details and return to flight.
2. Choose **Flights → Practice docking → Create two flights**. Return to **Range** and choose **Flights → End approach**. On **Plover**, press **T**.
3. Choose **Retrograde**, leave roll locked and enter `21.5` degrees. Switch **Jet steering** on. Choose **Engage retrograde**, enter `0.41` seconds and choose **Advance**. Wait for the clock to pause at 0.41 s.
4. From **Advance**, press **Shift+Tab** three times to reach **Torque & actuators**. Press **Enter**, then **Tab** to focus [Inspect](attitude_precision_ready.png). The yaw request reads **−2.35 k**.
5. Press **Enter** to read the [yaw torque request of −2348.97 N·m](attitude_precision_yaw.png). The short reading has a matching outline. Hovering over it still gives the same full value.
6. Press **Enter** to return to **Inspect**. Use **Shift+Tab** to reach **Torque & actuators** again, or **Tab** to reach **Play**. Leaving the readout also closes it. The steering mode, fuel and clock should be unchanged.

If several values use prefixes, **Left** and **Right** move through those values in either direction and wrap at both ends. The counter shows your place. The selected reading follows the pilot’s current data. If the last prefix disappears, focus returns to **Torque & actuators**. **Space** still controls the clock. **T** and **Esc** still leave Attitude outside text fields.

## Reproduce

Run these checks from the project root with Godot 4.7.2. The rendered command needs a display and records both Plover views at 1280 × 800.

```sh
python3 tools/check.py --suite attitude_precision --phase-timeout 0
python3 tools/check.py --suite attitude_precision --rendered --phase-timeout 0
python3 tools/check.py --suite attitude_menu --phase-timeout 0
python3 tools/check.py --suite attitude_ui --phase-timeout 0
python3 tools/check.py --suite attitude_day --phase-timeout 0
```

The test also uses the [long motor arms](../attitude-menu/README.md) and a rapidly rotating Spire in separate fixtures. Those cases exercise signed limits, commands, angular rates and slip in the same instrument. Compare the [steering guide](../../21-attitude.md) for the regular flight controls.

On the original panel at `bef6c24`, four of the five initial checks passed. `ATTITUDE_MENU.precision.keyboard` failed because **Tab** moved from **Torque & actuators** directly to **Play** even when Plover’s yaw request used a prefix.

The first rendered version passed 68 checks. On inspection, the outline touched the final **k** in the abbreviated request. A new pixel check measured zero clear pixels there. The revised outline uses the gutter on the aligned side of the text. The test now measures both edges on 16 readings, including the antialiased parts of each glyph.

The revised panel passed 64 headless checks and 84 rendered checks in Godot 4.7.2. Plover’s yaw request has three clear pixels beside the **k**. The smallest gap was two pixels on the rotating Spire’s rates and slip. The test sends keyboard and pointer events through the game viewport and checks accessible names. Physical keyboard and screen reader use remain unverified.

The unchanged Attitude menu (104 checks), instrument (63) and three-part flight (82) matched their earlier results.
