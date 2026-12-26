# Measuring passes in the atlas

**Pending human review.** [Pass analysis](../27-passes.md) is a read-only client of the [pass report](pass-report.md). The settings below are editable suggestions for a chart. They set no rule for a launch, a flight's lifetime or the number of targets.

## Ownership and timing

The [range adapter](../../client/flightline/navigation_map.gd) hands the atlas live flight numbers and primary keys. The [destination menu](destinations.md) lists body IDs as strings and other flights as integers. The selected craft survives a reordered fleet by object identity. Losing the reference returns selection to the current primary. A body with a name beginning with `peer-` does not refer to a flight.

The [atlas](../../client/atlas/atlas.gd) builds detached forecasts with those keys. If an edition disagrees with the live environment, the local conic remains visible with a warning and no transfer or pass query uses the disputed identity. Body menus, the home and root views and the atmosphere rings read the current catalogue and physical boundary. The runtime still uses Vela data. A future adapter can supply other catalogues once planetary data, flight and rendering agree on the edition.

The host hands the [worker](../../client/atlas/pass_job.gd) the same immutable navigation context, finished forecast references, offsets and copied settings. It never gives a worker a game node or the live command queue. The atlas replaces trajectories as a group when inputs change. The [reader](../../client/atlas/pass_view.gd) cancels on editing, a hidden view, a revised forecast or a changed target. Only the current job can publish. Exiting joins any remaining workers.

Every duration is relative to the observer's solved pose. Subtract the range clocks before applying the difference of pending intervals. Two flights with a common clock need not have integrated the same fraction of a tick. The quick reading, full plot and **Advance** action use that same convention. A pin at the range clock incurs zero additional wait. The time fields keep the original binary64 values until edited individually. The displayed decimal can be shorter than the stored offset. Entering the displayed digits explicitly replaces that value.

## Presentation

The starting search covers the forecast with time resolution 0.02 s and distance resolution 1 m. The search subdivides to these values. Actual uncertainty depends on the motion and input data. The chart samples once per three horizontal pixels with both endpoints included. It overlays measured events even when the ink would miss a short pass. Event rows page to fit the panel. Timing, distance, the two types of motion, relative speed and closing rate are available as text. Markers differ in shape and colour. Arrow keys move between events and Page Up and Page Down change pages.

A body's altitude subtracts the target's reference radius from the centre distance. Terrain, craft size and future guidance can change actual clearance. A second flight has no planetary altitude in this display. Where numerical uncertainty covers a zero separation, the display says approximately zero. A coincident point alone cannot establish contact or docking.

The [control tests](../../tests/astrodynamics/pass_ui.gd) exercise a nearly simultaneous start at 10¹⁵ s, two equal circular orbits, many laps, cancelled scans and selection changes. The [flight journey](../../tests/astrodynamics/pass_day.gd) checks actual launches, measured burns, two gravitating frames, independent disk restarts and a later physical reading. Keep unresolved windows explicit if the supplied motion bounds are insufficient.

## Review

Review labels, keyboard navigation, the starting precision and worker performance across realistic planet catalogues. Other approaches include asking for resolution on every scan, using a progressive plot or leaving the quick nearest-point button alone. The extra view can be detached without altering a flight or a saved plan.
