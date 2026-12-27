# Inspect the available steering

Start a fresh sandbox on **Spire**. Leave the clock paused.

![Spire with No steering authority immediately above Engage hold](spire.png)

1. Choose **Roll out** and open **Attitude** with **T**. Look for a bar beside **Hold** and **No steering authority** just above **Engage hold**. You can engage a heading even when the current hardware supplies no torque.
2. Click **Torque & actuators**. Inspect the three signed request and command pairs, the scale endpoints, wheel storage and available wheel and gimbal torque. Press **Enter** to close the details with focus still on the same control. Check that **Manual control**, **PREVIEW** and the clock stay unchanged. **Space** controls time outside text fields.
3. With no other flight, select **Target** and try **Engage target**. Check the warning. Choose **Hold**, type `bad` into the roll field and try **Engage hold**. The draft should remain editable. Open and close details again and check the value.
4. Return to **Flight**. Choose **Flights → Practice docking → Create two flights**. Select **Range**, then **Flights → End approach**. On **Plover**, press **T**. Choose **Retrograde**, enter `21.5` degrees with roll locked, switch **Jet steering** on and choose **Engage retrograde**.
5. Open **Torque & actuators** and **Advance** by `0.41` seconds. Check **Torque limited**, the signed limits around each axis and the fuel spent. Look for **Hover for full values** beside **Rotation**. Hover over the yaw request **−2.35 k** to read **−2348.97 N·m**. Hide the details. The hint should disappear while the warning, jet supply and fuel cost remain visible.
6. Select **Target** and pick **03 / Beacon House**. Choose **Roll locked** to free roll. The owner should still show **Retrograde** while you inspect the draft. Choose **Apply target**, then **Take manual control**.

![Plover turning under limited torque with the actuator details open](torque.png)

The [steering notes](../../21-attitude.md) describe the instrument. The request and command are estimates for the next control interval. The hover hint appears only in the expanded view when a reading uses an SI prefix. Assistive technology can also read the signed value in base units. The fuel counter includes main thrust during the current steering session.

## Reproduce

From the repository root with Godot 4.7.2, run the following checks. The second command needs a display and captures paused Spire and the Plover turn at 1280 × 800.

```sh
python3 tools/check.py --suite attitude_menu --phase-timeout 0
python3 tools/check.py --suite attitude_menu --rendered --phase-timeout 0
```

The automated test also places a Viaduct solid motor 7,500 m off each side of a Harbor Extended tank in separate fixtures. The exaggerated gap checks that large positive and negative limits fit, with the complete values in N·m available on hover. The clock stays paused.
