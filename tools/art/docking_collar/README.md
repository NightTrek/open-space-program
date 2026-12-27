# Haven 125 docking collar

[Mechanical study for #80](https://github.com/NightTrek/open-space-program/issues/80) based on the [9aa3feb game core](https://github.com/NightTrek/open-space-program/tree/9aa3feb10e1ea415ec7c9c5346fd6e2d4d065bda/core). Plover carries eight sliding hooks. Beacon House presents a continuous bearing shoulder. A robot can inspect the witness marks, grip a bridge handle and reach the hex fasteners from outside.

![Locked collar in section with the hook, follower and shoulder visible](views/locked.png)

Compare the [three registration cases](views/register.png) and the [locked exterior](views/exterior.png).

## Inspect the cutaway

From the repository root, use the standard Godot 4.7.2 stable editor.

```sh
godot --resolution 1280x800 -s tools/art/docking_collar/viewer.gd
godot --headless -s tools/art/docking_collar/check.gd
godot --headless -s tools/art/docking_collar/viewer.gd -- --smoke
```

- The viewer opens with the hardware locked. Press **1** then **P** to watch the complete approach, lock and release.
- The headless smoke check cycles all eight views. It also moves the camera 360 times, resets it and compares its transform exactly with the starting pose.
- Drag to orbit, scroll to zoom and press **R** to reset the camera. **C** switches between the complete assembly and a 90° section removed from both halves.
- Press **M** for side-by-side registration views. **P** plays or pauses the stroke. Drag the timeline or use **1–6** to inspect a specific pose. **Esc** leaves the comparison or closes the viewer.
- To write eight native PNGs and `cost.json` in one process, supply a fresh absolute directory outside the checkout on a machine with a display.

```sh
godot --resolution 1280x800 --rendering-method gl_compatibility -s tools/art/docking_collar/viewer.gd -- --dump /tmp/haven-125
```

## Reference geometry

The [practice kit](../../../core/berthing/kit.gd) places [Haven 125](../../../core/parts/structure.gd) at part 2 on each craft. Its outside diameter is 1,250 mm, rigid length 330 mm and clear bore diameter 862.5 mm. The [studio](../../../client/studios/structure.gd) treats the bore specification as a diameter. The profiles in [hardware.gd](hardware.gd) use millimetres and emit metre-scale meshes. The bore is inscribed in 144 facets.

Each [port](../../../core/berthing/ports.gd) faces local +Y. Its hull mount is 330 mm behind the free face. +X is right and +Z is dorsal. In receiver coordinates the chaser approaches along −Y, with X and Y reversed by a half turn around Z. Positive sight-right is opposite receiver +X. The **Compare** view overlays the two front indices at a common 340 mm gap. The amber index is inset to keep both marks visible.

For matched radii and opposed normals, the [geometric margin](../../../core/berthing/contact.gd) is 81.25 mm minus lateral error. A 100 mm right offset gives −18.75 mm. Rolling 15° moves an index but leaves the circular margin at +81.25 mm. The [flight model](../../../core/berthing/pair.gd) also considers crossing, compression and energy. It locks instantaneously at the measured pose. The following centred link motion is an original visual proposal.

## What moves

| Study time (s) | Motion and load |
| --- | --- |
| 0–2 | Close the 340 mm gap. Two compliant crowns each project 2 mm beyond the steel plane and compress against each other. |
| 2–3.5 | Each bridge advances 160 mm. The toe passes the shoulder with 13 mm nominal radial clearance. |
| 3.5–4.4 | Drop the hook 29 mm into the groove with 14 mm of axial space behind the shoulder. |
| 4.4–5 | The pads bear on the cross pin and draw the hook back 14 mm. The heel seats 50 mm behind the receiver plane with 16 mm radial overlap on its centreline. |
| 5–7 | The dark trace follows tension through the hook and shoulder. The draw pads react the pin force into Plover’s guides. Mint arrows show compression through the face stops. |
| 7–12 | Unload the joint, return the pads, lift the toes, retract the bridges, then separate. The crowns recover as the gap opens. |

The service handles provide a straight 58 × 37 mm opening under a 28 mm wide bridge. The section inset shows one mechanism in the radial–axial plane. The viewpoint removes the near cheek. Travel times, actuator internals, contact surfaces and colours are illustrative. The [art direction](../../../docs/08-engine.md#art-01--an-industrial-ocean-civilization) informed the ceramic shields, dark rails, cool indices and warm tunnel lights. [forge.gd](forge.gd) generates original profiles and fasteners locally. The viewer uses vertex colours and standard Godot materials. No imported models, textures or game asset changes.

## Evidence and limits

[check.gd](check.gd) checks the catalogue, three real practice-pair readouts and 241 poses per assembly, in 0.05 s steps including every stroke boundary. It projects the moving mesh bounds into station coordinates and sweeps boxes between poses against triangle bounds from the fixed guides. Separate checks cover attachment planes, seal squeeze, the shoulder, pocket, draw pads and pin contact. The complete run passed 31,740 assertions, including both the full and sectioned assemblies. Both assemblies retain at least 7 mm between bridge and index envelope and 21 mm between toe and pocket floor. The 0.002 mm numerical allowance accounts for single-precision transforms. These are geometric checks of this mechanism. They do not establish pressure integrity, structural capacity, drive force or flight admissibility.

The negative control lowers a hook before it clears the shoulder. The first run on the `9aa3feb` base and the final run identified the same interference. Run the control separately and expect exit 1.

```sh
godot --headless -s tools/art/docking_collar/check.gd -- --jam
```

```text
FAIL 3.000 s / dog 1 / toe to shoulder -16.000 mm
```

## Native rendering cost

The viewer builds meshes when switching between the section and exterior, moves them by transform and caches the 3D view when idle. Capture forces redraws, waits three frames per pose and records the next seven wall-clock intervals between completed frames before encoding each PNG. Draw and primitive counts are frame totals on the seventh sample. The registration diagram uses 2D drawing alone.

One native run used Godot 4.7.2 stable in Compatibility mode at 1280 × 800 with a 2× MSAA 3D viewport and a 1,024 px shadow atlas. The display was Xvfb with Mesa llvmpipe (LLVM 19.1.7, 256 bits) on a shared Xeon Platinum 8370C CPU. The X11 driver reported that it could not change VSync. Times below are rounded to whole milliseconds.

| View | Intervals | Draws | Primitives | Median (ms) | Range (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Registration | 7 | 269 | 12,853 | 608 | 384–705 |
| Section, six poses | 42 | 174–183 | 114,533–114,807 | 4,475 | 2,563–8,524 |
| Locked exterior | 7 | 199 | 149,205 | 4,947 | 4,368–6,567 |

After the camera reset fix, a repeat run produced the same eight PNGs byte for byte, with the same draw and primitive counts. The 42 section samples had a median of 3,901 ms and spanned 2,187–6,906 ms.

Software rasterization and concurrent work made playback slow on this machine. The pose buttons allow inspection one step at a time. Hardware GPU performance remains unmeasured. No new limits are proposed.
