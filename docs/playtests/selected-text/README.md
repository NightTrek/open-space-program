# Read selected text

Use the vertical bay in a fresh sandbox. In each field, look for dark lettering on a yellow-green selection and an amber outline around the whole field. Typing replaces the highlighted text.

1. With **Spire** on the stand and **Cask** selected, open **Library → Assemblies**. **Cask** should already be selected in **Assembly name**. Type `test` and leave the branch unsaved.
2. Press **Ctrl+F**, type `tank`, then press **Ctrl+F** again. The search should select the entire word. Type `pod`. Press **Esc**. Focus should return to **Library** in the workshop.
3. Choose **Roll out**. Press **H** for **Departure**. Click **Height**, press **Ctrl+A** and check the selected `150`. Type `155` and press **Esc**. The field should release focus while Departure stays open.
4. Choose **Guide to orbit**. Height is now read-only. Click it, press **Ctrl+A** and type `9`. The target should stay at 155 km and the flight clock should remain paused.

On macOS use Command in place of Ctrl. The final step arms guidance in this disposable flight.

![Assemblies with Cask selected in yellow-green inside the amber outline of the Assembly name field at lower right.](name.png)

The rendered test captured step 1 before typing, at the native 1280 × 800 resolution.

## Verification

Run the following from the project root using Godot 4.7.2. The rendered check needs a display.

```sh
python3 tools/check.py --suite selected_text --phase-timeout 0
python3 tools/check.py --suite selected_text --rendered --phase-timeout 0
```

The headless test checks keyboard input and compares workshop and flight snapshots before and after the edits. The rendered test also samples pixels in the name, search and height fields. It requires at least 4.5:1 contrast between the letters and highlight and 3:1 between the highlight and field.

All three native captures showed `#16191b` in the letter interiors and the adjacent field, with `#abd26a` behind the selected text. Both contrasts measured 10.23:1.
