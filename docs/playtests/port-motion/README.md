# Read motion at the docking ports

**Closure** tells you whether the gap is shrinking or growing. A plus sign in green means the ports are closing. A minus sign in amber means they are moving apart. When the speed rounds to **0.000 m/s**, the display drops the sign and uses the pale color of **Face distance**.

The **Right** and **Up** rows use the same rule for their offsets and rates. Zero at this precision can still include a small measured drift. The pilot, braking warning and contact solver keep the full readings. The change covers these five numbers only. Angles, including **Roll**, keep their existing degree formatting.

## Repeat the flight

1. Roll out **Spire** from a fresh vertical bay. Choose **Flights → Practice docking**. Keep Plover, Beacon House and their forward ports. Leave the default 200 km altitude, 40 m gap and active jets. Choose **Create two flights**.
2. Stay paused in **Exterior**. Read **+0.080 m/s** at the top right of the camera. The Right row shows +1.600 m and −0.025 m/s. The Up row shows −0.800 m and +0.015 m/s.

![The approaching pair with two port labels, positive green closure and signed side readings](open.png)

3. Press **G** for **Guide in**. Enter `18` seconds beside **Play** and choose **Advance** once. Wait for the clock to pause at T+18.00 s. The joint locked at T+14.96 s in this flight. A single caption identifies both ports. Closure reads **0.000 m/s**. The four side readings also show unsigned zeros. The 1.1 mm compression remains visible.

![The locked pair with a pale zero closure and unsigned zero side readings](locked.png)

4. Choose **Release** without advancing time. Closure changes to **−0.198 m/s** and the two port captions return. To check steering, click **Right** while paused, then **Clear commands**.

![The released pair at the same time with negative amber closure](released.png)

See the [docking guide](../../17-docking.md) for the cameras, steering and the difference between face distance and axial gap.

## Verification

Run from the project root with Godot 4.7.2. The rendered command needs a display.

```sh
python3 tools/verify.py --suite berthing_tags --phase-timeout 0 --jobs 1
python3 tools/check.py --suite port_motion --phase-timeout 0 --jobs 1
python3 tools/check.py --suite port_motion --rendered --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berthing_ui --phase-timeout 0 --jobs 1
python3 tools/check.py --suite approach_framing --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berthing_frames --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berthing --phase-timeout 0 --jobs 1
python3 tools/check.py --suite docking_day --phase-timeout 0 --jobs 1
```

On `170bdf3` the original code passed 28 of 39 checks. The first failure, `DOCK_DAY.motion.locked.closure`, showed amber −0.000 m/s. The measured closure was about −4.51 × 10⁻¹³ m/s.

The test drives the sandbox through its controls. It records the text and color sent to the HUD and reads the console labels. Separate checks use copies of the initial reading to exercise both signs of zero and values just below and above 0.0005 in magnitude. A positive speed that rounds to zero still triggers the original braking warning when braking is unavailable. The display uses the existing three-decimal formatting and introduces no cutoff for flight decisions.

The first rendered run failed at shutdown. All 45 assertions had passed, then the renderer reported two leaked textures. The rounding checks had opened an extra 3D flight view just to read four labels. Running those 15 checks alone reproduced both errors. Mounting only the 2D console produced identical readings and cleared the two errors.

With the isolated console, all 39 headless checks and all 45 rendered checks passed on Godot 4.7.2. The renderer exited cleanly. The three 1280 × 800 images above come from that run. Compared with the earlier labelled ports, the open frame is identical. Only closure and the four side readings changed at lock. After release, only the four side readings changed. The six existing docking suites passed another 762 checks.
