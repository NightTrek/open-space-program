# Holding AP or PE as the ship passes it

With no pin set, hold the centre of **AP** or **PE**. **Next** appears
if the forecast moves to the following orbit while you hold the label.
Release over the marker to pin that event. The marker uses the forecast
available when you release.

![Next appears above the mint AP label to the right of Spire. The new apoapsis is 49m 29s ahead.](ap_next.png)

## Try it on Spire

1. Choose **Roll out**, then **Guide to 150 km**. Pause in orbit near
   T+7 min. Press **M**, check for **Inertial**, then choose **Fit**.
2. Hover **AP** for apoapsis or **PE** for periapsis. Follow the countdown.
   Return to 1× and pause a couple of seconds before the marker. This
   flight reached AP around T+14m 26s and PE around T+39m 10s.
3. Hold the left mouse button at the centre of the label. Tap **Space**
   to resume at 1×. Keep holding as the ship crosses. When **Next**
   appears, tap **Space** again to pause.
4. Release over the label. The pin should jump to the forecast high or
   low point once. The clock should stay paused. Select **Clear pin**
   before trying a second hold.

To cancel, move clear of both the label and its dot, then release.
Moving back while still holding brings **Next** back. Switching to
Ground track with **C** ends the press. On a focused marker, **Enter**
and controller **A** still select immediately. Check for the focus
outline first.

## Compare the same two instants

Each build uses one continuous press on the same 48 × 34 button.
The game advances at 1× and pauses for pictures one physics frame
apart. Each row starts just before passage. The last two pictures show
the same simulation tick on the original and revised maps. Open a frame
at 1280 × 800 to check the text and ship together.

| Held marker | Before on both | Original after | Revised after |
| --- | --- | --- | --- |
| AP, right of Vela | [Tick 103909](ap_before.png) | [Tick 103911](ap_original.png) | [Next AP](ap_next.png) |
| PE, left of Vela | [Tick 282056](pe_before.png) | [Tick 282058](pe_original.png) | [Next PE](pe_next.png) |

The two earlier frames match across builds. At the later ticks only
362 pixels inside AP and 366 inside PE differ. The accessible description
keeps the new delay and altitude and adds “Next pass. Release here to
pin it.” The screenshots omit the operating system cursor.

The second line sits to the left to leave space for the pointing hand.
In a separate X11 run the tip of the 24 × 24 hand was at the centre
of each button. Both lines stayed clear in those two frames. Moving it
off centre can cover letters. The larger reading still shows the event
name, delay and altitude.

## Repeat the check

Use Godot 4.7.2 from the project root. The second command needs a display.

```sh
python3 -B tools/check.py --suite event_pass --jobs 1 --phase-timeout 0 --report reports/pass.json
python3 -B tools/check.py --suite event_pass --rendered --jobs 1 --phase-timeout 0 --report reports/pass-native.json
```

The [fixture](../../../tests/sandbox/event_pass.gd) uses the production
scene and Godot viewport input. It pauses between samples to capture
both sides of each crossing. It also holds just short of a crossing,
drags away and back while paused, and checks a fresh click after
cancellation. Release must leave the tick, craft, stage, workshop and
burn queue unchanged.

The rendered report saves four frames in `reports/pass-native.images/`.
To repeat the original comparison, copy just the fixture and its
[registration](../../../tests/suites/sandbox/event_pass.json) into a
separate checkout of
[`9688e55e`](https://github.com/NightTrek/open-space-program/tree/9688e55e6b42fe8f99afdd37860d688924b3e317).
The original passed 54 of 61 headless checks and 62 of 73 rendered
checks. The first missing cue was `PROGRAM.event_pass.ap.cross.cue`.
The revised map passed all 61 headless and all 73 rendered checks.
