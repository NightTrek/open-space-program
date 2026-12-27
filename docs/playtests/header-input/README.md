# Press the flight header at its lower edge

On the paused flight screen, click Map at (865, 117). Before the fix, Map lit up under the pointer but the camera took the press. The map should now open. One pixel lower, at (865, 118), a drag should still turn the camera in the exterior view.

These full 1280 × 800 captures show the starting positions before the test presses Save or uses the flight header.

![Spire on the pad with the eight flight header buttons](header_spire.png)

![Swift on the runway in a separate, single-flight session](header_swift.png)

## Try it in the sandbox

Roll out the stock Spire from the vertical bay and leave the clock paused. In another fresh session choose the aircraft bay and roll out Swift. Use the coordinates below at 1280 × 800, measured from the top left. Both endpoints in each range are included.

1. Press the middle of each button and repeat on its last two rows, y = 116 and 117. The action should match the middle. Use M to return from Map and Escape to close each panel.
2. Press a button, move away and release. The action should cancel. Scrolling on a button should leave the view alone. After zooming the exterior, double-click Flights and close the panel. The zoom should be unchanged. Fit still resets the camera by design.
3. Begin a drag below Sensors at (744, 118), cross up onto the button and release outside the view. Repeat with the other mouse button, releasing over the header. Each drag should turn the view and stop when released. Double-click the exposed sky to reset the camera. Scroll to check zoom.
4. Check a gap such as (584, 116). The camera still takes input there. C should cycle the camera and M should toggle the map. Both craft should remain at stage 0, paused at T+ 0 s.

| Button | Full horizontal span | Previously intercepted | Effect |
| --- | --- | --- | --- |
| Camera | 467–580 | 467–580 | Cycle Chase, Broadside and Pilot |
| Fit | 587–632 | 587–632 | Restore camera framing |
| Flights | 639–730 | 639–730 | Open the flight list |
| Sensors | 737–821 | 737–821 | Open the sensors panel |
| Map | 828–901 | 828–901 | Show the map |
| Burns | 908–997 | 908–997 | Open the planner |
| Descent | 1004–1111 | 1004–1019 | Open the descent desk |

Assembly bay starts at x = 1118, outside the camera input area. The Yaw and Centre overlap on the time strip is unchanged.

## Automated evidence

Run the following commands from the repository root with Godot 4.7.2 stable. The rendered check needs a display.

```sh
python3 tools/check.py --suite header_input --phase-timeout 0 --jobs 1
python3 tools/check.py --suite header_input --rendered --phase-timeout 0 --jobs 1
python3 tools/check.py --suite sky --phase-timeout 0 --jobs 1
python3 tools/check.py --suite flightline --phase-timeout 0 --jobs 1
```

The regression sends mouse and key events through the production viewport. It checks hover, left press, right press, both wheel directions and a double-click at each of the 609 button positions per row. It cancels presses off the button, checks for unwanted activation and separately triggers each action at its centre and at the two ends of the affected span. It checks every uncovered position in those rows (243 each), the entire first clear row (760), left and right drags across the boundary, and the lower edge at y = 650 and 651. It compares the full session snapshot and the saved checkpoint bytes after the sequence.

At revision `9aa3feb`, `HEADER_INPUT.Spire.Camera.row116` recorded 114 correct hover targets and zero successful press, right-button, wheel or double-click checks. The same 517 positions per row went to the camera on both craft. The initial headless run passed 56 of 112 checks. The rendered run passed 58 of 114, including both image saves.

The fix passed 112 of 112 headless and 114 of 114 rendered. The two native frames match the originals pixel for pixel. The unchanged sky and flightline suites passed 56 and 86 checks. The screenshots document placement. Input results come from automated viewport events. No physical mouse or keyboard was used.
