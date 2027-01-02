# Keep keyboard focus on the last page of Parts

[M50-179 · #505](https://github.com/NightTrek/open-space-program/issues/505) · Godot 4.7.2 · 1280 × 800

1. Start with **Spire** in the vertical bay. Choose **Engineering** or press **F2**. Leave the placement preview closed.
2. In **Parts**, leave the star off (gold, with no green underline) and keep **All categories** and **All fuels**. Click the search field and type `cockpit`. The first page shows six of seven matches.
3. Press **Tab** nine times from the search field. Look for the gold outline on **Gannet**. Move the pointer over **Swift canopy** at the top without clicking.
4. Roll the wheel down one notch. **Clear · 7–7 of 7** should appear. **Cormorant** should be the only row, with a gold outline. Scrolling alone should leave the preview closed.
5. Without clicking or pressing Tab, tap **Enter** once. Check for a single **Cormorant** placement preview and the **Esc Cancel** hint. Spire should still have seven installed parts with **#6 Cask** selected.

To cancel, move the pointer away from the rows and press **Esc**. If a tooltip closes and **Esc Cancel** is still visible, release the key and tap **Esc** again.

| Before the focus fix | After the focus fix |
| --- | --- |
| ![Only Cormorant remains and no part has a keyboard outline](before.png) | ![Cormorant has a gold focus outline before Enter](after.png) |

On the affected build the outline disappears and Enter does nothing. To recover, click Cormorant to preview it directly. To get the outline back first, click inside the search text, leave it unchanged and press Tab four times.

For a keyboard-only alternative from this fresh setup, press **F2** to return to the assembly floor. Press **Ctrl+F**, type `cormorant` and press **Down**. Check that Cormorant is outlined before pressing Enter. This opens a preview through the floor tray and leaves the Engineering focus check untested.

## Compare the controls

- Start again and press Tab **four** times to outline Swift canopy. Scroll down and back up. The first row should keep the outline through both changes. Enter should now preview Swift canopy.
- With Gannet focused and the preview closed, **Page Down** leaves the first page in place. For keyboard paging in Engineering, Tab to **›** (Next parts) and press Enter. The separate assembly floor tray supports Page Down on its tiles.
- Hold Enter on Gannet while scrolling down, then release it. Neither part should open. Repeat with the left mouse button held on Swift canopy and move the pointer before releasing. The replacement row should never start a drag.

## Run the checks

```sh
python3 -B tools/check.py --suite catalogue_page --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite catalogue_page --rendered --jobs 1 --phase-timeout 0
```

The suite sends simulated keyboard and mouse input through the game. It checks focus on the wheel press and after release, the preview, filters, paging controls, staging and clock. The rendered run needs a display and saves the view before Enter in `reports/rendered-catalogue_page.images/catalogue_cormorant.png`. Page Down and manual recovery are separate checks.

AI assistance was used for the tests and this guide.
