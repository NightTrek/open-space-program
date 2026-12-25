# Inertial and ground track charts

Pending human review. These display defaults leave the vehicle, environment, clock, fuel, saves and controls untouched.

## Reading the chart

The white arrow locates the active craft now. Bright green shows a coast above the air, amber shows a coast inside it and violet shows independent trajectories for other craft. A broken, dim line continues behind Vela. The diamond markers label the next high and low points and atmospheric and surface crossings, when present. The time ruler measures seconds ahead of the published simulation tick.

| Action | Result |
| --- | --- |
| Cycle camera | Switch between the orbital plane and the rotating surface map |
| Drag | Pan the chart |
| Right-drag in the inertial chart | Turn the observation plane |
| Wheel over the plot | Zoom at the pointer |
| Shift + wheel | Adjust the forecast duration |
| Hover the trace or the ruler | Read time, altitude, inertial speed and ground coordinates |
| Click a sample or drag the ruler | Pin a delay relative to the moving present |
| Click open space | Release the pin |
| Double-click | Restore the default time span, framing and orientation |

The ruler resolves the ambiguity when two samples overlap on screen. For a forecast longer than one revolution the chart draws the pass containing the selected time. The white arrow continues to show the current location. The time ruler still covers the full duration. This preserves sampling detail without building a path for every intervening revolution.

## Assumptions under review

- A powered craft cuts thrust immediately at the displayed state. Subsequent motion uses two-body gravity. The forecast omits drag, lift, control inputs, wind, burns and all other forces. The live solver continues to include its normal forces. Every published update starts a fresh prediction.
- A supported or secured craft has no free coast. The first intersection of the centre of mass with the spherical reference surface ends a forecast when the surface is active. The live contact solver also accounts for individual part geometry. The displayed time is a spherical crossing estimate. A ground event alone cannot establish that the crew will land safely.
- Density above zero enables the atmospheric boundary from the flight model. By default an unobstructed ellipse spans one period. A parabolic or hyperbolic forecast initially reaches twice the current orbital radius on the outbound branch. Zero gravity gives a straight path, initially covering one current radius at constant speed. A singular radial fall in a world without a surface ends at the point-mass singularity. These are chart defaults and leave the mission time range unchanged.
- The surface map is equirectangular with north up, zero longitude on the epoch launch meridian and east positive. Scale is measured along the central parallel. Polar widths are distorted. Longitudes wrap around the current projection centre so local trajectories can cross the date line. The sun and procedural relief match the flight reference with noise seed 368. Shorelines and lights are visual context only.
- Position and velocity use inertial SI arrays of three binary64 values. The flight frame places north along −X, the launch site at +Y and east toward −Z at epoch zero. Geographic coordinates rotate the position by the inverse of the configured body spin at tick / hz plus the forecast delay. A partial tick holds time awaiting the next integration step.

## Implementation and evidence

`core/projection/coast.gd` consumes a state using `read(state)`. It exposes `events`, `span_s`, `at(seconds)` and `curve(steps, horizon_s, turns)`. The optional turns argument offsets the sample start by whole periods. The horizon is measured from the present. The solver uses the shared universal anomaly functions and differentiates the two orbital-plane coordinates analytically for velocity. It suppresses undefined apsides for a circular orbit and an undefined inclination for a purely radial trajectory. The renderer converts positions to screen coordinates only after projection and recentering.

`client/projection/chart.gd` is a 1280 × 720 Control. The host calls `present(craft, others)`, `cycle_camera()`, `camera_name()` and `frame_all()`. Mouse input is local to the plot and ruler. Other controls and hidden views receive no chart commands. The primary drawing uses 184 anomaly intervals per displayed arc and each secondary drawing uses 96. Exact event times give the atmosphere its colour boundaries. Hover interpolates delay along a visual segment and then propagates to that time. The ruler maps directly to a delay.

Run `godot --headless -s tests/projection.gd` and `godot --headless -s tests/projection_ui.gd` with the six-axis solver, flight release and parts catalogue present. The first suite checks orbital geometry, event timing, Barker's equation, radial fall, near-parabolic limits, rotating references and invalid data. The second drives the scene through real pointer input and advances a live craft. A display run of the second suite also verifies 13 captures in `reports/projection_*.png`, including multi-orbit inspection, date-line crossing, descent and a stationary launch site.
