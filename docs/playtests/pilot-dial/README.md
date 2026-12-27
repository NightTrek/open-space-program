# Attitude and surface speed

A pilot needs to know whether a powered climb points along the flight path. The instrument puts the vehicle’s nose at the amber centre mark. A mint ring with three short bars shows forward motion. A crossed diamond means the velocity points behind the nose. At rest neither symbol appears. Displacement from the centre follows the rightward and upward components of the normalized velocity in vehicle axes. The rear cue stays in the corresponding part of the dial, so a centred diamond means moving tail first.

The speed and the marker use the same surface reference, including the rotation of the world. Both come from `Readings.attitude(craft)`. Heading follows the nose, measured clockwise from local north. It reads **—** at the pole and during vertical launch. The heading scale has ticks every five degrees. The blue and sienna horizon shows pitch marks ten degrees apart. The 30° and 60° lines have upright numbers where there is room between the moving cues. The minus sign marks pitch below the horizon. The amber index tracks bank against the upper scale.

Throttle is the setting the pilot requested. Thrust is the force the engine actually delivers. A rocket can read 100% and 0.0 kN while waiting for ignition.

## In the sandbox

The component is `client/sandbox/pilot_dial/dial.gd`. Its parent supplies the active vehicle through `present(craft)` and chooses when to display it. The instrument does not steer the craft, change the frame, capture pointer input or own keyboard focus. This test mounts it on the existing Range exterior at (520, 614), with the preceding panels hidden to isolate the instrument. The frame is 1280 × 800 and the dial is 240 × 180.

## Four flight states

Open each frame at its original size to read the instrument. The heading follows the nose even when the craft travels backwards.

| Native frame | Surface speed | Heading | Pitch | Throttle | Thrust | Motion relative to nose |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| [Spire on pad](pilot_dial_pad.png) | 0.0 m/s | — | +90° | 0% | 0.0 kN | Stationary |
| [Powered climb](pilot_dial_climb.png) | 8.2 m/s | — | +90° | 100% | 435.9 kN | Ring at centre |
| [Swift in a 31° bank](pilot_dial_bank.png) | 130.0 m/s | 090° | +12° | 0% | 0.0 kN | Ring above and right |
| [Inverted orbital coast](pilot_dial_orbit.png) | 3703.3 m/s | 270° | +0° | 0% | 0.0 kN | Crossed diamond at centre |

## Reproduce

```sh
python3 tools/check.py --suite pilot_dial --phase-timeout 0 --jobs 1
python3 tools/check.py --suite pilot_dial --rendered --phase-timeout 0 --jobs 1
```

The pad is a real Spire rollout. The powered climb follows a full throttle request, Stage 0 and exactly two seconds on the range clock. Two additional fixed poses use the physical model’s initial conditions to put Swift in a 31° bank with a 12° pitch and to send Spire eastward at circular speed while it points west. The orbit starts at 150 km. A left drag from (640, 360) to (602, 433) turns the chase camera toward space.

A separate case sets the local surface velocity to +170 m/s and the wind to −70 m/s along the same inertial axis. With the vehicle at rest relative to the surface, inertial speed is 170 m/s, airspeed is 70 m/s and the dial reads 0.0 m/s. The next pose moves 25 m/s relative to the surface. Other checks cover the pole, heading rounding from 359.9° to 000° and a speed just below 10 km/s.

## Verification history

Tested on Linux with Godot `4.7.2.stable.official.ed1daf0bf` against base `9aa3feb10e1ea415ec7c9c5346fd6e2d4d065bda` for M50-67. The scenarios use fixed initial conditions and no random input.

- On the clean tree, `python3 tools/verify.py --suite attitude_ui --phase-timeout 0 --jobs 1` passed 85 Python checks. The 15-second engine version probe timed out before the first game check. Repeating the `attitude_ui` phase with `tools/check.py` on the unchanged tree passed 63 checks.
- The first `pilot_dial` probe also timed out. Running `godot --headless -s tests/pilot_dial.gd -- pilot_dial` before implementation failed at `DIAL.entry` because the component was absent. Both startup failures preceded simulation.
- The first instrument passed 54 headless and 63 rendered checks. Inspection of the native frames found a pitch number under the banked nose mark and clouds behind the orbital dial. The revised dial moves numbers clear of the cues and the test checks the space backdrop.
- Two subsequent headless starts timed out at the same version probe. After confirming the installed engine in a fresh profile, the unchanged suite passed all 57 headless checks in 212.24 s. These include label bounds, one click reaching the button behind the dial (`DIAL.click`), an unchanged flight snapshot (`DIAL.untouched`) and the rotating-world readings (`DIAL.spin.*`).
- The native run passed all 67 checks in 526.56 s under Xvfb with software rendering. All 57 shared results matched the headless run exactly. The ten additional checks cover the four 1280 × 800 captures, the horizon in each frame, the bank direction and the dark sky beside the orbital instrument. The four linked originals match the SHA-256 digests in the renderer report.

## Reading limits

At native size the speed, heading and motion symbols stayed clear against the launch platform, bright water and dark sky. The 30° label sits above and left of the nose during the bank. In the orbital frame the ground is above the sky because the vehicle is inverted. The crossed diamond remains distinct from the climb ring.

The main figures use 17 px type. The 11 px pitch numbers and 12 px side labels are small in reduced previews. The side readout keeps pitch visible to the nearest degree when a marker leaves too little room for a scale number. This review covers the isolated instrument at 1280 × 800. The complete sandbox layout, alternative display scales, physical controllers and human acceptance remain separate checks. Run times include shared machine load and engine startup. No comparable frame-time measurement was taken.

The original vector artwork and sphere shading use only the built-in Godot font, the project’s coordinate conventions and physical readings. AI-assisted implementation and review by Codex for Open Orbit. No new artwork dependencies or simulation rules.
