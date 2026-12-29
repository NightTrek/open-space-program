# Read the distance between docking ports

**Face distance** measures straight from one port centre to the other. **Axial gap** measures along the receiving port’s axis. A negative gap places the chaser past the receiving face. **Side offset** combines the Right and Up offsets. The number on the dashed line in Exterior shows the axial gap.

## Try the default approach

1. In a fresh workshop, choose **Roll out**, press **F3** and open **Flights → Practice docking**. Keep Plover, Beacon House, active jets and the default distances. Choose **Create two flights**.
2. Stay paused. Select **Port**, **Instruments**, **Chase**, then **Exterior**. Check for a **40.00 m** axial gap, **1.79 m** side offset and **40.04 m** face distance. The docking clock should still read **T+0.00 s**.
3. Choose **Guide in**. Type `18` in the seconds field beside Play and click **Advance** once. At **T+18.00 s**, look for **LOCKED** and a positive **Compression** reading.
4. Choose **Release** while paused. **Axial gap** returns with the same magnitude and a minus sign. Closure turns negative and **SEPARATING** appears at the same time reading.

[![Default Exterior view with a 40.00 m gap and 40.04 m face distance](ordinary.png)](ordinary.png)

## Compare the long readings

These are artificial spacing checks. One gigametre (Gm) is one million kilometres. Keep the pairs paused.

For each row, choose **Range → Flights → Practice docking**, change only the indicated setup field and choose **Create two flights**. Each new pair starts at T+0.00 s on its own clock. Repeat the four camera views and finish in Exterior.

| Setup in metres | Before | Revised |
| --- | --- | --- |
| **Axial gap** `45000000000` | [![The gap loses its unit and the face distance spills outside its box](before.png)](before.png) | [![Face distance, axial gap and centre label each read 45.000 Gm](after.png)](after.png) |
| **Right offset** `45000000000` | [![The side offset ends in an ellipsis](side-before.png)](side-before.png) | [![Side offset and face distance read 45.000 Gm while the centre still reads 40.00 m](side-after.png)](side-after.png) |

Repeat with **Axial gap** `-45000000000`. Expect **-45.000 Gm**, a positive **45.000 Gm** face distance and **BEHIND PORT**. Create a fresh default pair to check the return to metres.

## Repeat the automated checks

Use Godot 4.7.2 and a display for the rendered run.

```sh
python3 tools/check.py --suite berth_distance --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berth_distance --rendered --phase-timeout 0 --jobs 1
```

The suite checks label fit, signed millimetres, centimetres and metre precision. With an axial gap of `999999.875` m and a Right offset of `999999.375` m, rounding promotes the gap to **1.000 Mm** while the side offset stays at **999.999 km**. Camera changes must leave the paused session unchanged.

The rendered run adds three Exterior captures to 198 checks. The default frame matched byte for byte across both builds.
