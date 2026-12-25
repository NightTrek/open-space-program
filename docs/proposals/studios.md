# Vehicle assembly studios

Proposed presentation choices for human review · YARD-01 through YARD-04. The tower and aircraft shop share one assembly graph and catalogue. These views impose no limits on mass, size, symmetry, stage count, placement or launch decisions. The following dimensions and controls concern presentation only.

## Inspecting a design

Drag with the left button to orbit. Drag with the right or middle button to move sideways or up. Shift and left drag keep the eye in place while looking around the shop. The wheel dollies in and out. Click either end of a labelled axis to face the craft from that direction. Double-click to frame the vehicle again. Arrow keys move the view and Home resets it while the viewport has focus.

Click a mounted part to select it. In connector mode, green plus signs indicate radial connections. Amber plus signs indicate stack or hinge connections. Leader lines point back to the exact anchor. A dimmer marker lies on the far side. In surface mode a click returns the first actual triangle, including its position and normal in that part's frame. Open collars and trusses can be picked through. Ghosts preview the proposed transforms. Green highlights identify the active selection and amber highlights identify its linked pieces.

## Interface

The host owns edits, simulation, serialization and selection. Create a Control from `client/studios/view.gd` and set its rectangle. Call `present(design, selected, ghosts, options)` after changes. The view copies snapshots. It never writes to the editor graph.

- `design` contains a bay of `vertical` or `horizontal` and an array of parts. Each item carries a stable integer `id`, a catalogue `part_id`, a full craft-frame `transform`, `parent` and the editor's stage, fill and enable state. Ghosts use the same resolved frame.
- Options include `mounts`, `axes`, `labels`, `surface`, `linked` as an array of IDs, `exploded` in metres per edge and `isolate` as a single ID. An exploded preview never changes an attachment or the corresponding physical state.
- Connect the signals `selected_part(id)`, `selected_mount(id, name)` and `selected_surface(id, local_point, local_normal)`. A drop handler can check `guides.mount_at(point)` and `hit_test(point)`, returning dictionaries or an empty result. A hit includes `id`, `point` and `normal`. All screen coordinates, including `project(id)` and `project_mount(id, key)`, are local pixels.
- Camera methods are `frame_all()`, `focus_part(id)`, `orbit(dx, dy)`, `pan(dx, dy)`, `zoom(factor)` and `axis_view(index, signum)`. A zoom factor greater than one brings the camera closer. The ruler measures length in the plane through the orbit target.

## Hardware shared with flight

Keep one instance of `client/studios/assets.gd` per viewer. Call `make(Catalog.get_part(item.part_id), material)` for a new MeshInstance3D. A null material uses the supplied flight finish. Assign the resolved transform beneath the vehicle root. Each baked mesh is centred on the local origin and fitted to the catalogue's `size_m`. Mesh identity uses namespace, revision and ID. Geometry and triangle accelerators are built on demand and released with their viewer.

For gear call static `Assets.brace(actor, item, host)` once per placement, using the gear and parent items in the same resolved craft frame. The support arms mount to the parent and become a visual child in gear-local coordinates. Their mass is included in the gear kit. They are outside the base wheel envelope and do not provide additional ground contacts. The wheel contact stays at the catalogue point. Static `Assets.nozzle_radius(part)` returns a nominal visible exit radius for the central motor bell. Exhaust begins at local Y equal to half the negative part length.

All exported meshes use +Y noseward, +X starboard and +Z dorsal. The aircraft shop rotates the whole displayed craft by −π/2 about X. Only the displayed root is translated to place the lowest visible point at the floor. Proposed parts also participate in the camera fit so a first tank cannot disappear below the deck. Both rooms cut away walls when the camera crosses them and expand around large designs. The launch tower uses the existing round turntable and overhead crane. The aircraft hangar has an open coastal apron, a vaulted roof, equipment trailers and a projected sky. Those fittings and the distant shoreline supply visual context only.

## Evidence

Run against the combined studio and catalogue branches using Godot 4.7.2 stable.

```sh
python3 tools/verify.py
godot --headless -s tests/studios.gd
godot --audio-driver Dummy -s tests/studios.gd
```

The test generates every catalogue entry, checks its mesh bounds, and drives the viewport with input events. It covers the actual mount anchors, surface normals, a ray through a collar, linked highlighting, preview updates, camera movement, dimension changes, landing gear supports and a blank bay. The rendered run checks six views for visible contrast and painted detail. Captures appear in `reports/studios_{tower,preview,engine,runway,tail,overhead}.png`. The assets and scenery are generated locally with no external textures or random streams.
