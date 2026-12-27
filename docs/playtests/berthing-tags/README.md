# Reading port numbers in Exterior

The approach planner identifies flights by number and name, such as
**02 Plover → 03 Beacon House**. The Docking header uses the names alone.
Each craft has its own part numbers. In this practice run both forward
docking collars are part 2.

## Repeat the flight

1. In a fresh vertical bay, choose **Roll out → Flights → Practice docking**.
   Keep **Plover** and **Beacon House**. Under **Target → Exposed collar**,
   choose **›** once. Only the target caption changes, to **Target port 6**.
   Use **‹** to return to port 2.
2. Leave the defaults at 200 km, 40 m axial gap, 1.6 m right, −0.8 m up,
   0.08 m/s closure and active jets. Choose **Create two flights**. Stay
   in **Exterior** with the clock paused. At **T+0.00 s**, follow each
   caption to its port and read the gap between the two craft.
3. Press **G** for **Guide in**. Replace the interval beside **Play** with
   `18` and choose **Advance** once. Wait for **T+18.00 s / Paused**.
   One caption now identifies both ends of the locked joint. The event
   display shows when the lock occurred, at **T+14.96 s** in this run.
4. Choose **Release** without advancing again. At the same **T+18.00 s**
   the two captions return, even with the port faces nearly coincident.
   Closure reads **−0.198 m/s** as the craft start to separate.

## Native captures at 1280 × 800

At **T+0.00 s**, the separate captions identify the selected ports.
The axial gap is 40.00 m. The face distance includes the side offset.

![Chaser port 2 on Plover and Target port 2 on Beacon House, with a 40.00 m gap](open.png)

At **T+18.00 s**, the joint caption points to the lock. The pilot can
read both roles and port numbers together.

![Chaser port 2 joined to Target port 2 with the clock paused at 18 seconds](locked.png)

## Manual checks

Read both roles without relying on color. Check the face distance and
closure at the top, the clear view of both craft, and the camera controls
at the bottom. The captions should stay separate as the gap closes.
Drag to orbit, pan with the right mouse button and scroll to zoom. A
port outside the view should lose its caption. Double-click to fit again.

## Automated checks

The `berthing_tags` suite sends viewport input to the sandbox using a
disposable slot. It checks the drawn captions, measures the type including
the outline and compares each plate against projected hull bounds, port
faces, the gap, both readouts and the footer. It compares the session
snapshot, camera pose, lens settings, port transforms and keyboard focus
before and after observing each view.

Separate layout cases use nine- and ten-digit IDs at the four corners of
three lens sizes, with the faces one pixel apart on each axis or coincident.
They also test offscreen positions and a visible centre gap. These cases
supply projected points directly. They do not alter the practice flights.
All 63 checks passed headlessly. The rendered run passed 67 checks,
including four PNGs for the rear port preview, open approach, locked
joint and release. The two flight captures above come directly from
that run. The existing approach framing and berthing UI suites passed
28 and 125 headless checks respectively.

Run from the project root with Godot 4.7.2. The rendered command needs a
display.

```sh
python3 -B tools/check.py --suite berthing_tags --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite berthing_tags --rendered --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite approach_framing --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite berthing_ui --phase-timeout 0 --jobs 1
```
