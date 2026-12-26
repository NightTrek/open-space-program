# Launch hardware in the near scene

**Interface proposal for human review.** The range and Worlds tasks touch the same [near-scene host](../../client/sky/world.gd). The shared edit is called M23-00 in the task graph. It records which version of the host the two features consume. Its evidence travels with the launch-site release. It does not ask the Worlds lead to implement or review a flight controller, runway or launch tower.

## Inputs and ownership

The [flight view](../../client/sky/view.gd) reads the original launch with [LaunchFrame](../../client/sky/launch_frame.gd). While in the correct primary it calculates a position relative to the camera origin, the full tangent basis, a true bearing, the bay and a wind vector in that basis. A formation trial or a different primary supplies an empty record. A missing final argument on the legacy five-argument call still displays the original Vela launch point.

The host passes the local placement to [Facility](../../client/sky/facility.gd). This child owns the launch tower, vapor, runway, markings and windsock. It returns a visual waterline offset in metres. Coastal scenery stays at the original reference point, independently of the facility. The underlying body map, light, atmosphere and surface presentation belong to Worlds. Moving the runway does not move islands or modify the environment record. These graphics do not supply contact impulses.

The craft position and local surface basis have to agree at display time. The existing host receives the solved world epoch in seconds. Its interpolated orientation includes the pending fraction of a physics tick. Resuming an old flight keeps the original launch epoch. A later renderer with a different interpolation policy can instead supply a complete display sample to both facilities and scenery.

## Display clock for Worlds

For an observer launched at `launch_s`, the last solved world time is `launch_s + tick / hz`. The flight camera displays a pose another `partial_tick / hz` seconds ahead. Pass that same display time to the facility, body-fixed geography and existing ocean and cloud animation. Otherwise two craft at the same place and time see different clouds when the player switches between them. The animation clock belongs to the view. Reading it leaves the physical state, atmospheric samples and save format unchanged.

The [sky shader](../../client/sky/vela.gdshader) still receives a time reduced modulo 65,536 s. Its cloud and wave patterns can jump at each wrap because their texture coordinates need not repeat on that interval. The wrap now lands at the same world time for all launches. The shader's single-precision clock can also round small time differences. The existing Sun and companion ephemeris queries use the solved epoch, which can trail the displayed pose by less than a tick. Vela retains its fixed work light. These are limitations of the current presentation for the Worlds lead to consider.

## Integration check

Run `python3 tools/check.py --rendered --suite pad_hardware --phase-timeout 0` and `python3 tools/check.py --rendered --suite pad_day --phase-timeout 0`. The `SKY.weather` checks launch two secured vehicles at different epochs. They read the active camera's sky material across a wrap, a flight change and a workshop restore. Each vehicle has a different pending fraction at the shared display instant. Keep the terrain and atmosphere modules replaceable. The [facility review](pad-hardware.md) covers geometry and observations. The launch-site changes introduce no real-world bodies, weather profiles, collision surfaces or gameplay restrictions.
