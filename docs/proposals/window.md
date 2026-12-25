# Meridian observation window

**Pending human review.** This is a presentation proposal for the [expedition routes](routes.md). It adds no progression, time, content, zoom or flight constraints. The route and vehicle remain authoritative. Camera orientation and selected body are local UI choices and do not enter a game save.

## Use

Create one `client/window/view.gd` Control below the expedition controls and call `present(ship.state, route, epoch_s)` after each advance, restore or vessel change. Supply a live Route instance at the same epoch as the ship. The viewport and procedural textures are created on first use and retained across visits. If a ship is coasting over Vela with no active route, the view uses the ordinary vehicle's altitude and orbital angle.

`cycle_camera()` returns the new mode. `set_camera(mode)` resets the chosen mode and `camera_changed(which)` lets a host update its caption. The 1280 × 800 view leaves room for navigation and the expedition footer. Drag inside the viewing area to turn, use the wheel to change scale and double-click to reset. The four body buttons also accept keyboard focus. `focus_body(id)` selects the corresponding survey target.

| Camera | What the player sees |
| --- | --- |
| `exterior` | Orbit the carrier or detached lander. The wheel changes stand-off distance. The default composition follows the local horizon or the solar direction on the interplanetary leg. |
| `cockpit` | Look out through the observation cupola. The instrument on the sill reads signed radial and tangential speed relative to the active primary. The wheel adjusts the optical field. |
| `survey` | Centre Vela, Skein, Orra or the Sun in a variable-field telescope. Read the centre distance, angular diameter, phase and vertical field. A nearer body can obscure the target. |

## Frame and light

The view evaluates the route in the current primary's frame, subtracting scalar metre coordinates before conversion to Godot vectors. Planar coordinates (x, y) map to (x, 0, −y). The spacecraft stays at the scene origin. Nearby hardware is built in metres from the remaining stages, with a crew cabin, radiator assembly, tracking collector wings, berthing adapter and optional four-legged lander. The lander becomes the origin on separation. The orbiting carrier remains at the solver's relative position, offset by the adapter length. A segment test hides hardware and labels beyond the local horizon.

The sky shader intersects each sight line with four analytic spheres using radius divided by centre distance. This keeps spacecraft-scale depth precision independent of astronomical distance. Angular diameter is twice the arcsine of the same ratio. Survey zoom changes the field of view, preserving relative directions and angular sizes. The lens readout describes the full vertical optical field before the surrounding UI covers its edges. The phase readout is the conventional distant-observer fraction derived from the Sun–body–observer angle. In low orbit, perspective changes how much of the visible terrain is illuminated.

The key light follows the Sun. Overlapping angular discs attenuate direct sunlight during an eclipse. This uses a flat focal plane over the small solar disc and the largest individual obstruction, so two simultaneous partial eclipses are approximate. Vela and Skein can also shadow one another's terrain. A cool fill, limb haze, glint and the stellar corona are artistic exposure choices. The geographies are illustrative, with non-rotating surfaces, moving cloud patterns, salt veins and craters on Skein, and dry terraces on Orra. They do not predict terrain in the separate local landing solver. All meshes and shaders are original. Noise uses seed 368 and the impact field uses seed 93243.

Coasting attitudes and ship dimensions are visual approximations. The collector hinges track the projected solar direction. During powered lander arcs the engine axis follows the acceleration implied by the route's cubic radius and angular-rate ramp, including gravity. The exhaust switches off during the phasing ellipse. Interplanetary impulses have no simulated duration. The window does not infer a continuous burn from them.

## Verification

Run `godot --headless -s tests/window.gd` for two actual launches, real camera input, instrument geometry, apparent size, eclipses, transfer, descent replay, powered ascent and rejoining. Run `godot --audio-driver Dummy -s tests/window.gd` on a display to also capture thirteen frames under `reports/window-*.png`. The rendered checks sample bright and shaded areas and colour variation separately from the interaction tests. They provide smoke coverage across graphics drivers. Review the saved frames for fit, material detail, readability and lighting.
