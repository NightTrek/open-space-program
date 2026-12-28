# Open Orbit flight reviews

Watch three matched sequences from the actual sandbox. Each comparison is silent, with the original 1280 × 800 game viewport between a title and captions. The recordings use Godot 4.7.2 on Linux with software rendering and scripted input. They show behavior on the listed revisions. Frame rate in the video does not measure game performance.

| PR | Recording | Duration | Text |
| --- | --- | --- | --- |
| [#114](https://github.com/NightTrek/open-space-program/pull/114) | [Keyboard and flight controls](flight-keys.mp4) | 59.08 s | [Transcript](flight-keys.vtt) |
| [#247](https://github.com/NightTrek/open-space-program/pull/247) | [Vela in Map and Burns](vela-coastlines.mp4) | 20.00 s | [Transcript](vela-coastlines.vtt) |
| [#259](https://github.com/NightTrek/open-space-program/pull/259) | [Unfinished burn entries](burn-drafts.mp4) | 42.25 s | [Transcript](burn-drafts.vtt) |

## Keyboard and flight controls

Compare the first parent `2dc5032` with merge `7a337f2` of `af126d4`. Start each revision with an empty profile.

1. In Assembly, roll out Spire. Leave the clock paused and click **Save all**.
2. Before each row below, click **Restore**, click the seconds field beside **Advance** and press **Escape** to clear focus. If needed, cycle the view with **C** until it says **Chase**.
3. For a button test, press **Tab** until its focus ring appears, then press the specified key once. For the two shortcut tests, skip Tab.
4. For Gear, restore the original flight first. Open **Assembly**, choose the **Aircraft bay**, roll out Swift and **Save all**. Repeat the reset in step 2 before each key.

The two times are seconds into the comparison, before and after the merge.

| Input | First parent | Merged | Starts (s) |
| --- | --- | --- | --- |
| Chase + Enter | Stage 0 activates | View changes to Broadside | 00.00 / 29.54 |
| Chase + Space | Clock starts at 1× | View changes to Broadside | 03.92 / 33.46 |
| 5× + Space | Clock starts at 1× | Clock starts at 5× | 07.83 / 37.38 |
| No focus + Enter | Stage 0 activates once | Same | 12.08 / 41.62 |
| No focus + Space twice | Clock runs at 1× and pauses | Same | 16.00 / 45.54 |
| Gear + Enter | Stage 0 activates | Gear switches off | 21.71 / 51.25 |
| Gear + Space | Clock starts at 1× | Gear switches off | 25.62 / 55.17 |

The merged Camera and Gear cases stay paused with Stage 0 available. Gear refers to the displayed control setting. Each side uses the production sandbox scene in Godot 4.7.2 on Linux with software OpenGL rendering. An external driver sent mouse and keyboard events to the game viewport and checked focus, flight state and button signals. Setup, Tab traversal and restores are cut between cases. Each action plays at 24 frames per second with the full 1280 × 800 viewport visible. The silent comparison adds labels above and captions below the game. A WebVTT transcript accompanies it.

## Vela in Map and Burns

The first 10 seconds show `ef47318`. The second 10 show the merge `5c3eb9a`. Watch the large landmass on the left of the globe. In Plane view, the revised planner keeps the map’s coastline.

Roll out stock Spire, use **Guide to orbit** with the default 150 km target, and pause at T+366. Open **Map** with **M**, select **Burns**, then click **Orbit** once to switch to **Plane**. Hold the left mouse button on Vela and drag up and to the right. Release and press **N** to return to the map.

Each run uses the production sandbox with a fresh profile. Scripted inputs replay the same gesture. The pointer and press ring show those inputs. The clock stays at T+366 and the burn queue stays empty. Both recordings use Godot 4.7.2 at 1280 × 800. The comparison adds titles and captions outside the viewport.

## Unfinished burn entries

The two passes use the same keyboard and pointer sequence in Open Orbit’s production sandbox. The first runs with [#254](https://github.com/NightTrek/open-space-program/pull/254). The second pairs it with [#259](https://github.com/NightTrek/open-space-program/pull/259). The build IDs in the header identify local integration commits.

1. Pause Spire in a 150 km orbit at T+366 s. Schedule and arm a 30 m/s tangential burn at T+455 s. Start a new burn at T+580 s and type `12.750` m/s. Leave it unapplied.
2. Return to Flight and advance 110 s. Open Burns with N at T+476 s. One burn has flown. Neither flight has a second burn scheduled.
3. On both builds choose New burn, enter 580 and 12.750, and add the burn. Leave it unarmed.
4. Type a lone minus sign into Outward, then change Epoch to 620. Drag 22 pixels from the previous P+ handle location in the direction in which P+ increases. Choose Update burn.
5. Check the first scheduled time. Enter `-1.25` in Outward and choose Update burn again.

Before, reopening resets the draft to T+536 and 0 m/s. Dragging clears the unfinished field and Update saves T+620 with zero outward velocity. In the paired build, reopening retains 580 and 12.750. The handle is unavailable while Outward is incomplete. Update leaves T+580 and 12.75 m/s scheduled. Completing Outward and choosing Update saves the new time while retaining the original tangential component.

The recording begins after orbital insertion and draft entry. It omits the solver wait during Advance. A visible cursor traces the scripted input. The title and captions sit outside the game viewport. The later burn remains unarmed.

## Build details

- Keyboard compares [2dc5032c](https://github.com/NightTrek/open-space-program/commit/2dc5032c34a20fb889255eec3313772de2189e39) with [7a337f28](https://github.com/NightTrek/open-space-program/commit/7a337f287052587d8144e0869ea19bbb0eb1ed1e). Each action starts from the same paused vehicle state on both builds. A physical keyboard was outside this test.
- Coastlines compares [ef473182](https://github.com/NightTrek/open-space-program/commit/ef473182ce3beea64cca261bbe93255ab33b6605) with [5c3eb9ab](https://github.com/NightTrek/open-space-program/commit/5c3eb9ab3a25120b39903056699139a65b877247). The cursor and ring show the scripted pointer input.
- Both burn recordings include the initial controls at [dc0bc32b](https://github.com/NightTrek/open-space-program/commit/dc0bc32bc9abe8037313dd46c0012988090146e2). The first local build, `21cdc3ed`, combines those controls with [80da8ee4](https://github.com/NightTrek/open-space-program/commit/80da8ee4caa75d6ec51af263279ed1a16e8c7920). The second, `760d24b`, combines [ae446708](https://github.com/NightTrek/open-space-program/commit/ae446708d739efe46e9c1eaefd68adacbfcb6c82), [2de4da33](https://github.com/NightTrek/open-space-program/commit/2de4da33a2ba94caf5da777df49da5a615584ba7) and the same controls. The flight centre chooser and the separate grounded-stage repair differ between builds. The recordings use matching flight states and commands through the attempted drag. The comparison covers these specific inputs only.

[Check the six files](SHA256SUMS). The two local burn builds are identified by their source commits above. The evidence branch stores media separately from the game.
