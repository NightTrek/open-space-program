# Leave Flight centre without activating a held button

[M50-173 · #487](https://github.com/NightTrek/open-space-program/issues/487) · Godot 4.7.2 · Linux X11 · 1280 × 800

## Interrupt a launch

1. Start with Spire in Assembly and zero flights. Press **F1**.
2. [Hold the left mouse button on **Launch from Vela…**](held.png). Keep the pointer there and press **F1** again.
3. Look **before releasing**. The [original](before.png) opened the chooser behind the parts tray. With the [fix](after.png), Assembly shows Spire. Release the mouse. The chooser should stay closed with zero flights.

Repeat over **Back** and near the bottom of each bay card. Spire should stay active. The original could switch to Swift on **Aircraft bay**.

In a fresh session, press **F1** and click **Launch from Vela…** normally. Press **Esc**, then **Enter** with focus back on Launch. [The chooser should reopen](fresh.png) exactly once.

## Check two flights

1. **Roll out** Spire. Stay paused. Press **F1**, click **Launch from Vela…**, select the **Swift** example and choose **Roll out**.
2. Press **F1**. With **02 Swift** selected, hold the left mouse button on **01 Spire**. Tap **F1** to return to flight and **F1** again to reopen Flight centre. Release only after reopening.
3. Expect **02 Swift** selected and **Resume flight** focused. Click **01 Spire** to preview it. Repeat the interruption on **Resume flight**, then preview Spire again and repeat on **Open bearing**. Swift should stay active and paused throughout.

## Run the regression

```sh
python3 -B tools/check.py --suite launch_chooser --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite launch_chooser --rendered --jobs 1 --phase-timeout 0
```

| Build | Headless failures | Rendered failures |
| --- | ---: | ---: |
| Original [6f156a7d](https://github.com/NightTrek/open-space-program/commit/6f156a7d62106946a2ce8eb4af38c0193db9df5b) | 14/243 | 14/250 |
| First fix for Launch, bays and Back | 4/243 | 4/250 |
| Complete fix including flight rows and destinations | 0/243 | 0/250 |

On the original and first fix, the hidden row tried to read `line` on `Nil`. Resume and Open bearing also sent requests while hidden. The complete fix logged no engine errors.

In the first comparison, six of seven suite captures matched byte for byte. Only the header in `launch_chooser.png` differed. The original and first fix showed the 4.2-second **Workshop saved** notice. The complete fix showed the ordinary **0 flights** and **00:00:00**.

To check that difference, a separate replay clicked **Save all** on both builds and waited for the notice to expire. Both passed 21 checks. The saved views matched each other exactly, as did the ordinary views. The same 1,486 pixels changed in both comparisons, all in the header.

A separate window input replay supplied the four linked images. The original failed three of 38 checks and the complete fix passed all 38. The held and deliberately reopened views matched byte for byte.

AI assistance was used for the fix, tests and this playtest.
