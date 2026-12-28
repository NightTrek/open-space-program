# Find a menu in a Flight checks ZIP

Use the original `flight-checks.zip` and a trusted checkout with the test registry for that run. The viewer needs Python 3.10 or later and its standard library. It runs offline without Godot. Keep the archive and the viewing file in a private folder.

## Review the assembly confirmation

Check the [run and artifact](../developer-experience.md#check-a-github-artifact) independently. Set `DIGEST` to the artifact's `sha256:…` value from GitHub. From the repository root, substitute your own local paths for the example filenames.

```sh
python3 -B tools/flight_frames.py flight-checks.zip --suite assembly_shelf --archive-digest "$DIGEST" --output assembly.html
```

Open `assembly.html` locally and choose **assembly_review.png**. Look for the removal confirmation with **Cancel** focused. The [test](../../tests/drafting/assembly_shelf.gd) records this after moving from Cancel to Confirm and back. The [menu declaration](../../tests/suites/drafting/assembly_shelf.json) also includes the branch, port and aircraft views.

With a keyboard, press Tab to reach a filename and Enter to focus its heading. Press Tab once to reach **Back to pictures**, then Enter to return to the same filename. From there, Tab and Shift+Tab move between links in the list.

The page and terminal identify each image by its case, basename, pixel dimensions, byte count and SHA-256. The case for this dialog is `ASSEMBLY_UI.png.review`. Its entry is under `screenshots` in `rendered.json`. A full hosted ZIP puts the PNG at the root beside `checks.json`, `rendered.json` and `checkride.log`.

## Find another view

- Use `python3 -B tools/check.py --list-suites` to find suite names and screenshot counts. Try `python3 -B tools/journey_card.py assembly_shelf` to see the expected filenames. Substitute the suite name you want in both the card and viewer commands.
- A journey card shows focused output paths. A custom `--report report.json` places pictures in `report.images/`. Use the original full ZIP for this viewer. A focused report or live-check summary cannot replace it.
- Omit `--output` for a terminal listing only. The viewer checks both complete reports, the production log and all registered images before listing the chosen suite. A suite with no pictures cannot produce a viewing file.
- If you lack an independent digest, omit `--archive-digest`. The content checks still run. A matching digest alone cannot establish the source, revision, attempt, exit status or approval.
- For a rejected bundle, keep the original. Use `python3 -B tools/dev.py evidence flight-checks.zip` to inspect the full evidence privately. A failed or incomplete run may still have an artifact. Keep attempts separate.
- Choose a fresh output name in a writable private folder. Existing files stay untouched. An interrupted write can leave an empty or incomplete file. Use another fresh name to retry. The script-free page embeds only the selected PNGs and never starts a server or opens a browser. It preserves the original picture bytes. Review visible content and image metadata before sharing any picture. Keep logs, private paths and unreviewed files local.

## Check the viewer offline

Run `python3 -B tools/test_review_evidence.py` and `python3 -B tools/test_flight_frames.py`. The second command builds temporary ZIPs using the assembly menu declaration and synthetic pictures. It checks each picture’s links in both directions, compares the embedded bytes, changes an unrelated image to check rejection of the entire bundle and verifies that an earlier output survives.
