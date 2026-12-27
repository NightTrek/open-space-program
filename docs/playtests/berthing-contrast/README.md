# Read the docking camera controls over clouds

**Drag to orbit**, **right-drag to pan**, **scroll to zoom** and **double-click to fit** work directly over the instruction line. A dark backing keeps those words legible as clouds pass underneath. The opening between the hint and the camera angle stays clear.

## Repeat the check

1. In the vertical bay, roll out **Spire**. Choose **Flights → Practice docking**. Leave Plover, Beacon House and both forward ports selected. Keep the 40 m gap, 200 km altitude and active jets. The paused preview shows both port tags and a 40.0° exterior view.

![Plover and Beacon House in the practice preview with camera instructions in the lower left](preview.png)

2. Choose **Create two flights** and stay paused. Start each gesture over the words at the bottom of the camera. Orbit, pan, zoom and double-click to restore the original framing. The pair, clock and closure should stay unchanged.

![The exterior camera at T+0.00 s with clouds behind the instruction line](exterior.png)

3. Choose **Chase**. Plover now fills more of the view and the right caption reads **74.8° / CHASE**. Repeat the gestures. Double-click restores the Chase framing.

![The chase camera, both forward port tags and the clear strip between the hint and the mode](chase.png)

The [docking guide](../../17-docking.md) covers flight controls and the port camera.

## Verification

Run these commands from the project root with Godot 4.7.2. The rendered check needs a desktop display.

```sh
python3 tools/verify.py --suite port_motion --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berthing_contrast --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berthing_contrast --rendered --phase-timeout 0 --jobs 1
python3 tools/check.py --suite port_motion --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berthing_tags --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berthing_ui --phase-timeout 0 --jobs 1
python3 tools/check.py --suite approach_framing --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berthing_frames --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berthing --phase-timeout 0 --jobs 1
python3 tools/check.py --suite docking_day --phase-timeout 0 --jobs 1
```

At 1280 × 800 the original 13 px hint measures 460 × 18 px. The existing 44 px footer holds a 476 × 26 px backing, with 8 px of horizontal padding and 4 px of vertical padding. Its size follows the font metrics. The hint and mode keep their original baselines and colors.

For each full-strength text pixel, the test compares its linear luminance with the darkest pixel within the three-pixel outline, using a 7 × 7 sample. Even with that favorable background, some letters over the clouds fell below 4.5 to 1. The test also places white and black swatches behind the instruction on the same camera and compares every pixel of the text area. This checks the specific captions at the tested size. It does not establish general accessibility conformance.

The original display on `1f61741` passed 32 of 35 headless checks and 47 of 59 rendered checks. The first failure was `DOCK_DAY.contrast.preview.backing`. The actual cloud views reproduced the weak contrast in every camera. Each white swatch exposed 194 weak samples. Black swatches and the right captions passed. After extending the save check to the actual workshop and backup files, all 35 headless observations were unchanged on that original display.

The revised display passed 35 of 35 headless checks and 59 of 59 rendered checks. Each image had 242 full-strength instruction pixels. Their coordinates were unchanged. The measured instruction area was identical over the white and black swatches.

| Camera | Original minimum | Original samples below 4.5 | Revised minimum | Revised samples below 4.5 | Clear gap before mode |
|---|---|---|---|---|---|
| Practice preview | 3.64 | 15 | 10.14 | 0 | 125 px |
| Exterior | 3.69 | 14 | 10.14 | 0 | 261 px |
| Chase | 4.05 | 6 | 10.14 | 0 | 281 px |

The new backing starts at (25, 556) in the preview and (24, 647) in flight. Comparing the three pairs of full-size PNGs found no changed pixels outside that rectangle. The minimum contrast for the right caption stayed at 7.59, 7.94 and 10.47, respectively. Two separate verification attempts timed out at the engine version check before any assertions ran. The successful retry used the same source and timeouts.

All 801 checks in the seven existing docking suites passed. These include camera framing, port labels, the motion display, the flight controls, contact, release and a saved pair restored in a fresh process.
