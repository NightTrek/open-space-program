# Spire to orbit

[Watch the sandbox flight](sandbox-flight.mp4) · [Read the timed transcript](sandbox-flight.vtt) · [Verify the downloads](SHA256SUMS)

Spire starts as a seven-part design. Two Sprit boosters bring it to nine parts. The built-in guidance flies the rocket to a 150 km orbit around Vela. The flight ends by restoring the workshop and inspecting the same orbit.

| Video time | What to look for |
| --- | --- |
| 00:00 | Start in the vertical assembly bay. Find Sprit, preview a mirrored pair and attach both boosters to the lower tank. |
| 00:11 | Inspect the stages, file the design and roll out. |
| 00:19 | Open Departure. Set up Guide to orbit with the simulation paused. |
| 00:25 | Advance the flight. Watch the turn, then look for separation at 00:36.71 and inspect both pieces in Flights. |
| 00:44 | Coast toward apoapsis. The upper engine starts again to circularize. |
| 00:53 | Read the flight instruments. The engines are off. Both apsides round to 150 km. |
| 00:56 | Advance another 45 seconds on the inertial map, switch to ground track and open the atlas. |
| 01:11 | Save both pieces and the workshop, return to Assembly, restore and check the map. |

At T+385 s the simulated periapsis was 149,989.45 m and apoapsis was 150,021.66 m. At T+430 s the primary still had 3,172.34 kg of propellant. The complete checkpoint matched after Restore and when a fresh process opened it. The film ends before the detached stage lands. The [longer save experiment](https://github.com/NightTrek/open-space-program/issues/50#issuecomment-8132503959) is a separate test.

## Two short comparisons

Both comparisons show the earlier build first, then the updated build. The same action sequence runs on a fresh instance of each revision.

| Clip | How to repeat it | Visible result |
| --- | --- | --- |
| [Parts tray](assembly-focus.mp4) · [Transcript](assembly-focus.vtt) · 24 s | In the normal assembly bay press Ctrl+F, Down, Right. Hover over Wayfinder, move off it and press Enter. | At 00:07.21 the help card disappears. At 00:19.21 Swift’s card returns. Enter selects Swift on both builds. Only the updated card displays the placement instructions. |
| [Optional event chart](orbit-events.mp4) · [Transcript](orbit-events.vtt) · 14 s | On the enlarged test chart pin Ground crossing. Click the visible centre of the Apoapsis caption and move away. | At 00:04.57 the old pin clears. At 00:11.57 the new gold pin stays on apoapsis. The readout shows +0.9 s and 16.31 m. |

The enlarged event chart is a test surface for [#241](https://github.com/NightTrek/open-space-program/pull/241). Mounting it in the standalone game belongs to [#233](https://github.com/NightTrek/open-space-program/issues/233). Its clock stayed at 0 s, and the vehicle and controls matched the starting snapshot on every sample. The pointers aim at the visible caption on each build, so the click coordinates differ.

## Capture and verification

| Capture | Code revision | Git tree |
| --- | --- | --- |
| Before | [#242 · ac70c22](https://github.com/NightTrek/open-space-program/commit/ac70c22e485b16a8ea57e487d785daccb85a607b) | `c943b795aa46d62458c8302ffdf5fb3a9913bf25` |
| After and full flight | [#245 · 22e9b41](https://github.com/NightTrek/open-space-program/commit/22e9b41bf4a0ac2599a1baedfcd3898f4be5ba54) | `365010ed018dbb14b1f3b18cdcc7298b453a3beb` |

The [#245 merge](https://github.com/NightTrek/open-space-program/commit/e977079f27c9265117782e6c1f2fe3300adace86) has the same tree as the updated capture. These recordings represent that revision. See the [hosted checks](https://github.com/NightTrek/open-space-program/actions/runs/52180656624) for the automated evidence from that review.

Godot 4.7.2 stable rendered a 1280 × 800 viewport on Linux with software rendering. A test driver sent input through the game viewport. The production walkthrough uses a fresh profile and the game’s own Advance control, with intervals of 15, 65, 65, 75, 90, 75 and 45 simulated seconds. Those 430 seconds include 240 advancing-clock frames with pauses around the actions. The selected playback cadence does not measure rendering performance. The tray uses a pointer marker at the injected coordinates. A native hover hint briefly appears in some flight views.

The silent H.264 files keep the entire viewport. The title and action captions sit outside it. All 2,993 frames were decoded after export. The flight has 1,997 frames at 24 fps, the tray has 576 at 24 fps and the event chart has 420 at 30 fps. The VTT files contain the same descriptions as the visible captions. Run `sha256sum -c SHA256SUMS` from this folder to check the six files.
