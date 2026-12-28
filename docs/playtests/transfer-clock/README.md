# Read a transfer schedule

The **T+** rows show elapsed flight time since rollout. **Delay** counts forward from the last solved flight tick. At T+420 s, a capture at T+10915369.57 s is still 10914949.57 s away.

![The Orra transfer with three T+ flight times shown in days, hours and minutes](days.png)

For a burn at least a day after rollout, **≈** marks the nearest minute. A day is 24 hours. Shorter times keep their hundredths of a second.

Choose **Show seconds** to see all three epochs to the hundredth. From **Compare**, press **Tab** and then **Enter**. Choose **Show days** to go back. The units button’s accessibility description includes all the burn times in seconds since rollout, to two decimal places. It stays available in either display mode. Changing the display leaves the flight, inspection pin, forecast and burn queue untouched.

[Exact seconds](seconds.png) · [Original view of the same transfer](before.png)

## Try it

1. Follow the [Spire flight to Orra](../../25-interplanetary.md) to a 150 km orbit at T+420 s. Pause and open **M → Open atlas**. Choose **Orra** in the target list, then **Transfer → Compare**.
2. With a 120 km capture altitude, zero earliest delay and 50% correction, choose the fourth cell in the bottom row. Select **Prograde** and preview the route.
3. Compare the T+ readings below. The timeline should keep its **+126.33 d** pin in both views.

| Burn | Rounded T+ | T+ in seconds |
| --- | --- | ---: |
| Depart | 22d 12h 14m | 1944841.28 |
| Correct | 75d 11h 53m | 6522761.03 |
| Capture | 126d 08h 03m | 10915369.57 |

The comparison uses the same paused Spire flight at tick 50,400 on both builds. Only the time rows and their heading differ. To cancel a held **Show seconds** press, press **Esc** before releasing the button. On return, the previous display mode should be intact.

The regression also checks the shorter two-burn flight to Skein, a midnight rollover, keyboard and pointer access, text fit at 1280 × 800 and clearing old times when an estimate changes.

```sh
python3 tools/check.py --suite transfer_clock --phase-timeout 0 --jobs 1
python3 tools/check.py --suite transfer_clock --rendered --phase-timeout 0 --jobs 1
```
