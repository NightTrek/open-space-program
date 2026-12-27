# Spacecraft finishes

Compare four inspection covers at the same scale, exposure and lighting. The left column uses the [flight paint shader](../../../client/flight_art/paint.gdshader) directly. The right uses [estimated finishes](finish.gdshader). The comparison scene and its alternative shader live entirely in this tool.

![Current flight paint and estimated finishes in the workshop, in sunlight and in shadow. Each pair includes a front and grazing view. The bottom row shows the smaller workshop render.](comparison.png)

## Reproduce the comparison

From the project root, use standard Godot 4.7.2 stable. The pixel and palette checks run without a display. The capture needs a display with the compatibility renderer.

```sh
godot --headless -s tools/art/finish_lab/test.gd
godot --rendering-method gl_compatibility --audio-driver Dummy --resolution 320x180 -s tools/art/finish_lab/capture.gd
```

For the Mesa software setup used below, prefix the capture command with `LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=2`. The 320 × 180 host window has no effect on the offscreen camera dimensions.

The second command replaces 14 transparent PNGs, a labeled `comparison.png` and `metrics.json` in the ignored `tools/art/finish_lab/reports/` directory. The checked-in sheet is a review example. Each frame has a larger unlabelled original in the generated report, except the small pair shown at native resolution. No animation clock or randomness enters the scene.

## Controls

Each cover is 0.80 m across. A flat face and curved shoulder show the base color and the highlight separately. The orthographic camera at (0, 0, 5) m looks down −Z with +Y up, showing 1.50 m vertically. Each cover turns about the vertical axis from face-on to 68° off normal. The three front-facing cards use 80%, 18% and 4% linear gray from top to bottom. Only the four covers swap materials. The mounts, marks, references and camera stay fixed within each pair.

| Cover | Vertex RGB | Roughness | Metalness |
| --- | --- | ---: | ---: |
| Ceramic shielding | eeeadd | 0.78 | 0 |
| Machined metal | 9ba5a8 | 0.24 | 1 |
| Painted panel | e45b2a | 0.42 | 0 |
| Optical glass | 08263a | 0.08 | 0 |

These are artistic estimates. Glass models an opaque dark optic with a polished face. Transmission, surface scratches and machining direction are outside this comparison. Both alternatives use Burley diffuse and Schlick GGX specular. Flight paint varies roughness and albedo with procedural wear and infers metalness from brightness. The alternative uses the table directly with a specular setting of 0.5.

Use the `LIGHTS` entries in [capture.gd](capture.gd) or the report to inspect the exact rigs. Each source lists the XYZ vector toward the light, its sRGB hex color and its energy multiplier. The vectors are normalized by the light orientation. Reflection colors run from zenith through horizon to ground. The workshop uses a warm key and cool fill. Sunlight uses one direct source. Shadow removes the sun and retains cool bounced light. This approximates a shaded vehicle without an occulting mesh or shadow pass.

The renderer uses sRGB vertex colors, linear tone mapping at exposure 1.0, and 8-bit sRGB PNG output. Full views are 832 × 240 with 4× MSAA. The 208 × 60 workshop view disables MSAA, reduces the shoulder from 72 sides and 12 steps to 12 sides and two steps, and omits fasteners and fine markings.

## Measurements

The [meter](meter.gd) counts fully covered pixels in each fitting's column, including the flange and bar, excluding the cards, background and partially covered edges. A high pixel has any channel at 255. Black means all three channels are zero. These count display endpoints only. They cannot recover how far the light exceeded the display range.

Readability uses the contrast between the white bar and the center of the face. Decode sRGB to linear relative luminance Y, average each 7 × 7 patch (one pixel at low detail), then divide `max(Y) + 0.05` by `min(Y) + 0.05`. A ratio near one makes the mark difficult to separate by luminance. This observation sets no acceptance threshold.

### Software-rendered example

The sheet above used Godot 4.7.2 stable on Linux with Mesa 25.0.7 llvmpipe, OpenGL 3 compatibility and two software raster threads. The table gives high pixels as a share of all four fittings and the four mark contrast ratios in **ceramic, metal, paint, glass** order. No fully covered pixel reached black. Card readings matched across every pair.

| Light and angle | Flight high | Estimate high | Flight contrast | Estimate contrast |
| --- | ---: | ---: | --- | --- |
| Workshop 0° | 0.58% | 0.30% | 1.04 / 2.19 / 3.39 / 10.14 | 1.15 / 4.95 / 2.50 / 9.53 |
| Workshop 68° | 0.55% | 0.18% | 1.07 / 2.08 / 3.07 / 5.25 | 1.18 / 4.15 / 2.20 / 3.16 |
| Sunlight 0° | 1.14% | 1.52% | 1.05 / 2.24 / 3.35 / 9.93 | 1.17 / 6.65 / 2.64 / 13.72 |
| Sunlight 68° | 1.15% | 2.09% | 1.09 / 2.17 / 3.57 / 7.85 | 1.21 / 6.68 / 2.38 / 7.00 |
| Shadow 0° | 0.00% | 0.02% | 1.03 / 1.55 / 2.05 / 2.60 | 1.13 / 1.99 / 1.84 / 2.58 |
| Shadow 68° | 0.00% | 0.06% | 1.04 / 1.71 / 2.46 / 2.83 | 1.13 / 2.71 / 2.13 / 2.80 |
| Workshop 0°, low | 1.64% | 0.84% | 1.01 / 2.29 / 3.34 / 10.48 | 1.15 / 5.02 / 2.51 / 9.61 |

The white mark almost disappears on ceramic in both versions. A dark mark is worth trying there. The metal estimate improves mark contrast in every view, while the painted panel loses contrast. The largest increase in clipping occurs in grazing sunlight.

Godot reported **9 visible draw calls** in every view and **11,828 primitives** at full detail versus **836** at low detail. These are viewport counters before annotation. They describe the work submitted and give no measure of GPU time. Pixel values can vary across drivers.

## Provenance

The inspection covers, flanges, marks, layout, lighting and estimated shader were generated with OpenAI Codex for Open Orbit under the repository license. The [project mesh helper and palette](../../../client/flight_art/geometry.gd) supply the primitives and vertex colors. The renderer uses Godot's procedural sky and fallback font. No external textures, models, measurements or photographs were imported.
