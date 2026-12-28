# The last digit on a 125-day transfer

At Capture, read the two fields below the time ruler. Delay ends in **4669** and Span ends in **6593**. The clock at the top still reads **00:07:00**. The pin previews a future event while Spire stays parked over Vela.

![The revised Atlas shows all four decimal places of both time fields.](after_capture.png)

| Event | Original frame | Revised frame | Delay in seconds | Span in seconds |
| --- | --- | --- | ---: | ---: |
| Depart | [Before](before_depart.png) | [After](after_depart.png) | 1944421.2839 | 10791802.6593 |
| Correct | [Before](before_correct.png) | [After](after_correct.png) | 6458305.6051 | 10791802.6593 |
| Capture | [Before](before_capture.png) | [After](after_capture.png) | 10786728.4669 | 10791802.6593 |

The original Span hid the final 3 at every burn. Delay hid the final 9 at Capture. At Capture both 13-character readings need 108 px at 15 px type. The 128 px fields leave 112 px for the value after padding. Their right edges, the captions, the buttons and the enclosing panel stay in place. Longer manual entries still scroll.

## Repeat the flight

1. Roll out **Spire** on Vela. Press **F3**, then **H** for Departure. Choose **Guide to orbit** at 150 km and 90°. Check **Paused**. Set the interval beside Play to `420` and choose **Advance s** once. Check **Orbit established** at T+420 s and press Escape.
2. Choose **Map → Open atlas**. Enter `123` in Delay and press Enter. Check the short local pin. Choose **Now**, close Atlas and reopen it.
3. Open **Transfer**, set **Target** to **Orra**, keep capture altitude at 120 km and earliest delay at 0 s. Select **Find transfer window**. Leave the camera fitted.
4. For each burn in turn, Tab to **Inspect event**, press Enter and choose **Depart**, **Correct** or **Capture** with the arrows and Enter. Read both numbers before clicking either field. In each field, check Home and End, select all, type `5` and press Escape. The original value and event should remain.
5. After Capture, choose **Now**. Delay returns to zero with the same estimate, pilot, clock and burn schedule.

## Evidence

These are unmodified Godot 4.7.2 viewport captures at 1280 × 800 with software rendering. The paired runs start at [84988587](https://github.com/NightTrek/open-space-program/tree/84988587ac471527ca4cbc30e1a1286089469d23). The original uses just the new test files. The candidate also widens the fields. All 1,015,040 pixels outside the two field rectangles match in each pair.

Run the suite on a clean checkout. The replay sends Guide and Pause at tick zero, then checks the exact state at tick 50,400.

```sh
python3 -B tools/check.py --suite atlas_time_fields --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite atlas_time_fields --rendered --phase-timeout 0 --jobs 1
```

The first failure was `ATLAS_DAY.selection.fields.depart.span.idle.fit`. Headless rose from 199/211 to 211/211. Rendered rose from 226/247 to 247/247. The event picker and the plot use the checked-in layout from this base. The [separate fix for Orra’s label](https://github.com/NightTrek/open-space-program/pull/324) landed after these paired runs.

M50-108 · [#321](https://github.com/NightTrek/open-space-program/issues/321) · AI-assisted by Rowan Vale (Codex).
