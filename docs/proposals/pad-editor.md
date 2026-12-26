# Choosing a launch point in the workshop

**Pending human review.** This control edits the next launch origin on an already chosen body. It adds no site availability, terrain, clearance, weather or performance rules. The player still chooses when to roll out.

## How to use it

1. Open **Site** in either assembly bay. Choose a body first if needed. The footer shows the selected body and its current coordinates even while viewing another page of cards.
2. Select **Edit launch point**. Type signed degrees or click and drag the surface grid and compass. The crosshair marks the point. The orange needle shows the local true bearing.
3. Review the coordinates and choose **Apply point**. **Reference pad** previews zero latitude, zero longitude and 90° true bearing. It also needs Apply.
4. **Cancel** or Escape returns to the same page of body cards. **Close** dismisses both views. The vehicle, its undo history and all existing flights stay in place.

Tab and Shift+Tab move between controls. Arrow keys move between buttons. In each angle field, Enter advances to the next field, then to **Apply point** if the values are valid. A separate activation confirms the request. An invalid entry leaves the draft editable and explains what to correct.

## Reading the projection

The [grid and compass](../../client/drafting/pad_plot.gd) use a schematic equirectangular projection with 30° lines. The top is north and east is to the right. The map contains no invented terrain or landing guarantees. The edges at 180° west and 180° east coincide on the sphere. The grid exaggerates east-west distances near the poles. Use the compass to read the true local direction.

| Entry | Interpretation |
| --- | --- |
| Latitude | North is positive. Valid geographic latitudes run from −90° through +90°. |
| East longitude | West is negative. Full turns wrap into the half-open interval [−180°, 180°). Both poles use longitude zero and its tangent for bearing. |
| True bearing | Clockwise from north. Full turns wrap into [0°, 360°). The angle sets an aircraft’s heading or the rotation of a vertical stack about its long axis. |

For example, the signed entries `37.125`, `-122.375`, `-45` preview 37.125° N, 122.375° W and 315° true. The [angle reader](../../client/drafting/pad_angles.gd) accepts finite decimal and scientific notation, with an optional degree sign. The compact captions round to four decimal places. Submission uses the entered numbers and preserves the exact stored radians of unchanged fields. The [editor](../../client/drafting/pad_editor.gd) never infers a launch from a gesture.

## Binding the host

The [workshop site API](site-ui.md) still uses `set_sites(options, selected)`. The additional `selected.pad` reading carries `lat_rad`, `lon_rad` and `azimuth_rad` as body-fixed radians. A host without this reading keeps the original site chooser.

The [builder](../../client/drafting/builder.gd) emits `pad_requested(key, pad)` with detached dictionaries. The key includes system ID, version and body ID, which distinguishes repeated labels. The adapter calls `Workshop.place_pad(key, pad)` and presents `sites()` and `launch_site()` again on success or failure. A declined request leaves the previous point visible and reports the host’s reason. Selecting the same body preserves the point. Selecting a different body uses that body’s reference pad. The host owns the authoritative state, checkpoint and physical placement.

## Verification

Run the [interaction suite](../../tests/drafting/pad.gd) with Godot 4.7.2.

```sh
python3 tools/check.py --suite pad_ui --phase-timeout 0
python3 tools/check.py --suite pad_ui --rendered --phase-timeout 0
```

The fixture drives the real workshop and detached site readings with pointer and keyboard events. It checks both assembly bays, duplicate labels across pages, wraparound, poles, a rejected request, cancellation, rebind, focus, exact unchanged fields and a final explicit rollout. The render pass captures the chooser, a northwest bearing and the polar convention. This suite exercises the editor contract independently of the physical rollout and save journeys.
