# Island flight visualization

**Human review pending.** These are visual assumptions for the Vela supply run. No gameplay, hardware or contributor restriction is proposed. The renderer reads a SIM-01 snapshot. It cannot change a mission, pilot command, contact force or save.

## Integration

Instantiate `res://client/air_art/view.gd` beneath the cockpit at 1280 × 800. Pass aircraft state to `present(state)` after a simulation advance, restoration or control change. SIM-01 uses forward, left and up in metres. The view converts a position to Godot `(-y, z, -x)` and the body-to-world quaternion to `(-qy, qz, -qx, qw)`. Deck top, heading, spacing and dimensions follow the supplied rectangles. The painted runway number is the rounded magnetic-style heading in tens of degrees, with 36 representing north in this local frame.

The host can call `cycle_camera()` or `set_camera(mode)` and read `mode`. The available views are `chase`, `cockpit` and `external`. Drag rotates, the wheel changes framing and a double-click restores the selected camera. Input starts in the central opening between instrument panels. The external cameras stay above the sea or runway to keep the horizon visible. Very close inspection can enter the hull, and distant objects disappear beyond the camera's drawing distance.

## Assumptions to review

- The visible twin-float courier matches the reference 16 m span, 4° dihedral, 2.8 m propeller offset and the simulator's wheel and float contact stations. The shell represents the reference design even if aerodynamic coefficients or dimensions change. Equipment cases disappear when released. They have no independent trajectory here.
- The model draws wheel compression using deck height and the reported maximum spring travel. Screen-space propeller exposure blends into a translucent rotating disc at speed. The analog panel illustrates RPM, airspeed, roll, pitch, altitude and power. Use the cockpit telemetry for numerical values.
- Islands, towers, lamps and cargo yards are scenery. The simulation owns deck and flat-water contacts. Leaving the illustrated routes can take a pilot through scenery. Adding terrain collisions would require shared elevation data and a separate human decision. Leaving the existing contacts unchanged preserves the two guided runs and the water recovery.
- Sky, waves and wake use a seamless texture with seed 45911. Shoreline geometry uses seed 91837. Sun direction, cloud drift and ocean highlights are artistic choices. The windsocks use the local wind. Wakes follow the current hull heading and speed, without retaining a history of turns.
- The compatibility viewport uses two-sample anti-aliasing on hardware. Known software rasterizers skip multisampling. In a shared llvmpipe trial the median of nine frames during a crossing was 438 ms with multisampling and 175 ms without. This is a relative observation on a contended CPU. Recheck on target hardware before making a performance claim. The sample setting is local to `view.gd` and reversible without altering simulation data.

## Verification

Run `godot --headless -s tests/air_art.gd` to exercise snapshot replay, viewport input, wheel travel, opposing control surfaces, both default water corridors, a changed deck, and restoration. On a working display run `godot --audio-driver Dummy -s tests/air_art.gd`. The rendered run checks for painted surfaces and sky or sea inside the instrument opening and saves eight frames to `reports/air-*.png`. Inspect the threshold markings, route visibility, moving dials, wake and panel clearances alongside the complete cockpit.

A separate integration pass can start with the default aircraft, issue `guide` and observe parking at Shoal. Repeat from launch with `divert` for Alder. On another guided run, issue `fail` after 45 seconds and inspect both floats at water contact. These times describe examples and impose no deadline on flight.
