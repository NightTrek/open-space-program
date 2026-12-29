# Read the sideways error on approach

In the docking console, **Right** and **Up** show the two signed components of the sideways distance between ports. The number beside each offset is the drift rate. At long range the offsets used to lose their last digits and unit.

| Before | Revised |
| --- | --- |
| [![Instruments with the ends of both offsets cut off](before.png)](before.png) | [![Both signed values and their rates fit](after.png)](after.png) |

## Compare near and far

1. Roll out from the Workshop. Press **F3**, open **Flights** and choose **Practice docking**. Keep the default practice craft.
2. Set **Right** to `-1234567` m and **Up** to `1334994` m. Choose **Create two flights** and keep the clock paused.
3. Cycle through **Exterior**, **Port**, **Instruments** and **Chase**. Look for **−1.235 Mm** and **+1.335 Mm**. One megametre is 1,000 km. The drift rates stay at **−0.025 m/s** and **+0.015 m/s**.
4. In **Exterior**, click the seconds field and press **End**. Rest the pointer over each offset in turn. The full value in metres should appear to the left of the instruments. Keep an eye on the other row and on the caret.
5. Repeat in a fresh practice pair with the default offsets. **Right** should read **+1.600 m** and **Up** should read **−0.800 m**.

| Right at 150% | Up at 150% |
| --- | --- |
| [![Full Right offset without covering Up](right.png)](right.png) | [![Full Up offset with Tilt and Roll visible](up.png)](up.png) |

[Long range in Chase](chase.png) · [Close approach in Instruments](close.png)

## Check a moving value

The rendered check keeps the pointer stationary and changes the exact reading by 0.375 m in a test view. The compact reading stays the same. The open tooltip should show the new value and then the restored value while the seconds field keeps focus. This part exercises display updates without advancing the simulation.

```sh
python3 tools/check.py --suite docking_offset --phase-timeout 0 --jobs 1
python3 tools/check.py --suite docking_offset --rendered --phase-timeout 0 --jobs 1
```

The images use the same camera change from [#392](https://github.com/NightTrek/open-space-program/issues/392) on both sides. The only change between the two comparison builds is in the console. The commands above exercise the console independently.
