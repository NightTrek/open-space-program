# Wide local orbit map

The flight deck can offer a large map without changing its clock or pilot. The adapter uses the same trajectory, camera, planet shader and event markers as the detailed chart. The standard sandbox launch remains unchanged by this component.

## Hosting the instrument

After the real Range is ready, instantiate `res://client/sandbox/orbital_view/view.gd` and call `mount(deck)` once. The view attaches itself to `Range/Chart`. Call `activate()` to expand the plotting layers and `deactivate()` to restore the original controls and geometry. Calling either twice has no extra effect.

The host owns the top 56 logical pixels and the surrounding panels. Hide controls that would cover the expanded map and restore them on return. The deck handles M, steering, thrust, staging and time. Opening Atlas hides the local chart. The selected point is still pinned when you return.

## Inspecting a 200 km orbit around Vela

These 1280 × 800 captures show the sandbox rehearsal in Godot 4.7.2. The isolated test hides the surrounding panels and leaves the top 56 pixels free for the host’s pilot bar.

The white arrow marks the craft now. Blue and green diamonds identify the nearest and farthest points of its orbit. Their colors match the dots on the time ruler.

![Vela and the current orbit, with the ruler at zero and both orbital heights labeled](orbital_view.png)

Drag the ruler three quarters of the way across. The amber ring shows the predicted position in 38 minutes and 43 seconds. The white arrow stays at the current position.

![Amber pin on the left of Vela and the corresponding ruler selection at 38 minutes 43 seconds](orbital_pin.png)

## Try it

1. Press **M** to switch between the exterior and the map. Check the body and flight phase. At rest you can inspect the world. The time ruler appears once the craft has a future path. Under power the forecast assumes immediate cutoff. Atmospheric drag is excluded.
2. Drag to pan or use the wheel to zoom around the pointer. Right-drag turns the inertial view. Press **C** to switch to Ground track and inspect the flight over the rotating body. Changing frames clears the pin and fits the view.
3. Follow the white craft marker and the arrows on the predicted coast. Gold marks the part of the path within the atmosphere. A faded broken line passes behind the body. Purple marks other pieces of this flight.
4. Point to a future position to preview it. Click the path or drag the time ruler to pin the reading. A pin stays at a time offset from the live craft as the clock advances. It does not schedule a burn. Shift plus wheel changes the forecast length.
5. Use **Fit** or double-click to clear the pin, reset the view and return to the normal forecast. Focus **Open atlas** and press **Enter** to inspect the wider system. Escape returns to the chart under the deck's usual pause rules.

## Check the integration

Run `python3 tools/check.py --suite orbital_view` and repeat with `--rendered` on a display. The test mounts this view on the real sandbox deck using the built-in two-vehicle rehearsal. It exercises the controls, opens and closes a flight report and Atlas, and restores the detailed chart. It compares the pilot and complete flight snapshot before and after inspection. A second scenario starts on the pad and checks the transition to a powered ascent.

The original 736 × 341 plot occupies 24.51% of the 1280 × 800 screen. Uniformly scaling the planet and trajectory by 40/23 brings the plot to 1280 × 593.04, or 74.13%. The scale bar, labels and hit tolerance grow with the plot. The compact readouts and ruler stay at native scale. The dimensions apply to the sandbox's fixed logical canvas, which the project scales uniformly on other displays.

## Limitations

The local inspector predicts a two-body coast for the selected flight's pieces around this primary. It does not simulate a planned thrust schedule or all other flights. Use Atlas to inspect other worlds or target another flight, and Burns to rehearse engine operation.

## Check the enlarged labels

The shared plot now samples the event names, event details and scale label at the enlarged plot's local scale. The detailed chart keeps automatic font sampling. Open the same orbit in both views and check that each caption fits its panel, the scale label is readable and the markers still coincide with the plotted events. Repeat with `python3 tools/check.py --suite plot_captions --rendered` after changing the shared plot.
