# When is Roll out available?

M50-193 · [#530](https://github.com/NightTrek/open-space-program/issues/530)

Start a fresh sandbox at 1280 × 800. **Spire** stands in the vertical bay. Find the green **Roll out** button near the top right, between the **Save workshop** and **Flight centre** icons.

1. Press **Ctrl+N** for **New launcher**. Look for **Choose first part** and the **Capsules** tray. The disabled button should look muted, with both the rocket and **Roll out** still clear.
2. Hover over the button. Check for “Place a first part before roll-out.” Click it. The stand should stay empty.
3. Move the pointer over the empty stand. Press **Ctrl+F**, **Down**, then **Enter** to preview **Wayfinder**. Check for **Preview only**. Roll out should stay disabled. Press **Tab** to focus **Place first part · Wayfinder**, then **Enter** to install it.
4. Check that **All parts** returns and Roll out turns green. Hover to see the launch site. Click the vehicle name without editing it, then press **Tab** five times. A white outline should mark Roll out. Stop before pressing Enter.
5. Click the plane icon at the top left for **Aircraft bay**. With **Swift** on the stand, repeat steps 1–4 using **Swift canopy** in place of **Wayfinder**. Look for **New aircraft** and **Cockpits**.

## Compare the top right corner

These 1280 × 800 frames come from the same Assembly test on Godot 4.7.2, Linux X11. The empty stand uses a dark plate in both views. Before the change, the rocket is difficult to see even though its outline is present.

| Original empty stand | Revised empty stand |
| --- | --- |
| ![A very dark rocket beside the dim Roll out caption](before.png) | ![A muted rocket and matching caption on the disabled button](after.png) |

The green button returns when the first part is in place. This example shows Wayfinder installed. To match the tray in the image, search for `drum` after installation.

![An installed Wayfinder with a green Roll out button](installed.png)

## Repeat the checks

Run from the repository root with Godot 4.7.2. The second command needs a display and checks the rocket and caption separately.

```sh
python3 -B tools/check.py --suite assembly_floor --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite assembly_floor --jobs 1 --phase-timeout 0 --rendered
```

AI-assisted by Rowan Vale (Codex).
