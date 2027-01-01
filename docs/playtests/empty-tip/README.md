# Read New vehicle over bright sky

[M50-187 · #520](https://github.com/NightTrek/open-space-program/issues/520) · Godot 4.7.2 · Linux X11 · 1280 × 800

An empty launcher can be kept in the Library. The pointer hint on **New vehicle** explains how. In the vertical bay the second line crosses a cloud, so this hint now uses the same opaque slate and light lettering as the rest of the toolbar.

## Try it

1. Start in the vertical bay with Spire. Press **Ctrl+N**. The empty stand should say **New launcher** with **Roll out** unavailable.
2. Press **Ctrl+F** to focus Search parts. Locate the page with a plus between the site and the yellow folder.

![Empty launcher with the Search parts field focused and no hint open.](clean.png)

3. Hover over the page with a plus. Hold the pointer still until the two lines appear. Read “Keep an empty draft” where the cloud crosses the text.

### Before

![The translucent popup lets the cloud show through the draft instructions.](before.png)

### After

![The same two lines on opaque slate. The Library instruction is clear over the cloud.](after.png)

4. Move away. The hint disappears, search keeps its focus and the design is still empty. Press **Ctrl+N** again. A single new draft should open. Hovering alone must never save or launch a vehicle.

The popup still spans 390 × 53 pixels at (577, 33) in this replay. The two captures without a hint match byte for byte. With the hint open every changed pixel lies within the popup.

## Check the contrast

In the unscaled PNGs, sample the solid letter at (712, 67) and the background directly above it at (712, 66). Both locations are cloud in the clean frame. Coordinates start at the top left.

| Frame | Letter | Background | Contrast |
| --- | --- | --- | ---: |
| Before | `#dfdfdf` | `#7f7e7a` | 3.05∶1 |
| After | `#f3f5f6` | `#282c30` | 12.86∶1 |

The earlier 2.98∶1 sample in #520 used the antialiased edge at (711, 67). Moving one pixel above the solid stroke avoids the blended edge. The regression separately checks a minimum 4.5∶1 against black and white behind the panel, independent of the current sky.

## Reproduce

Run from the repository root with Godot 4.7.2 and a display for the second command.

```sh
python3 -B tools/check.py --suite empty_tip --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite empty_tip --jobs 1 --phase-timeout 0 --rendered
```

The same script on `661561e0` passed 20/21 headless and 23/24 rendered. Only `PROGRAM.empty_tip.contrast` failed. The revision passed 21/21 and 24/24. The replay uses simulated keyboard and pointer events, the native tooltip delay and a temporary save slot. It checks accessible text properties. Screen reader speech and other display scales remain untested.
