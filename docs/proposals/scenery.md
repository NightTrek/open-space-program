# Flight visualization review

The renderer takes a copy of the active flight snapshot. It has no authority over launches, piloting, physics, save formats, crew safety, vehicle designs or recovery. The following items are visual approximations and open design questions.

- A tank's projected area sets its radius, with the payload width used as a fallback for zero area. Its length is a visual estimate from propellant volume. The capsule, engine bell, ribs, fairings and deck scale for recognition. The rendered shell is unsuitable for collision, capacity, load or clearance decisions. Should the yard eventually supply physical part transforms and meshes?
- The inspection camera follows the active craft. An uninterrupted separation briefly shows a tumbling spent stage. Time jumps beyond that effect skip the animation. There is no independent debris trajectory in this view. A future debris simulation should publish actual transforms and custody before salvage or collision mechanics use them.
- The Vela backdrop uses a procedural sea, islands, clouds and a compressed spherical limb. Its sun, moon and stars are scenic. Navigation, lighting predictions and solar power must use the authoritative ephemeris when available. Reentry glow and spray are illustrative and cannot establish damage or landing thresholds.
- Mouse wheel framing multiplies distance by a relative step, with no prescribed zoom range. The previous 0.55× and 2.4× stops were removed. Inspect very close views for clipping into the hull. Double-click restores the whole craft. Enlarging visible detail has no effect on simulation state. Review keyboard and controller camera input with the rest of the input design.
- Software rendering exercises the compatibility path. Test frame timing and readability on the project's intended graphics hardware before choosing any quality preset or platform target. No new gameplay restrictions are proposed here.

## How to inspect

Run `godot --headless -s tests/scenery.gd` for state, camera and geometry checks. On a working display, run `godot -s tests/scenery.gd` to capture seven frames in `reports/art-*.png`. Inspect the interstage connection, plume and tower clearance, separation, the planet's limb, entry, recovery lines and waterline. The image checks look for the vehicle's orange paint inside the cockpit's visible corridor. They do not replace review of the final instrument overlays.
