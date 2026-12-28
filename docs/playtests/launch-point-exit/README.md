# Roll out with a launch point still open

The chooser shows the **applied** coordinates. If you arrive from the launch point editor, an amber line explains that rollout discards unapplied entries. To keep working on a draft, use **Cancel** and press **F1**. Choose **Apply point** before starting a flight from the edited location.

1. On the fresh Spire bench, open **Vela → Edit launch point**. Type `42.25` for latitude. Leave the editor open.
2. Press **F1** and choose the launch site in Flight centre. Check for the applied latitude of 0° above the preview. Tab to **Roll out**. Both the selected row and the confirmation button describe the effect on unapplied edits.
3. Choose **Cancel** and press **F1**. The original latitude field still has focus and contains `42.25`.
4. Open the chooser again and choose **Roll out**. Exactly one new vehicle starts at the applied latitude of 0°. A visit from the flight map shows the ordinary hint. Reopening the launch point editor shows the applied location.

## Same input, before and after

[Before at ae44670](https://github.com/NightTrek/open-space-program/tree/ae446708d739efe46e9c1eaefd68adacbfcb6c82)

![Spire preview showing the applied coordinates and a general editing hint](before.png)

With the launch point editor open

![Spire preview with the warning about unapplied edits below the launch coordinates](after.png)

Both images are unedited Godot 4.7.2 captures at 1280 × 800 on Linux using software rendering. The added input sequence ran on the earlier and revised chooser. The check covers control descriptions and real focus movement. Audio from a screen reader was not tested.

```sh
python3 -B tools/check.py --suite launch_chooser --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite launch_chooser --rendered --phase-timeout 0 --jobs 1
```
