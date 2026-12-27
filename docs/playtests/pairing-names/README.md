# Choose vehicles and collars in Docking setup

Hover over an arrow to see which side it changes and what it will select. Choosing a different vehicle starts that card at its first exposed collar. The picker retains the complete vehicle name. Its accessibility description includes the current collar and face.

## Try it in a fresh sandbox

### Practice docking

Give Spire a long name such as **Vela orbital survey vehicle carrying the long range recorder**. Choose **Roll out → Flights → Practice docking**. Both cards start at **#2**. Plover has only one exposed collar. Beacon House has two.

![Practice docking with Plover as chaser, Beacon House as target and independent collar selectors](practice.png)

Tab to **Next target collar** and press Enter. Beacon House should change to **#6** while Plover stays on **#2**. The same arrow now offers **#2** because the choices wrap. Click it to return to #2.

### One existing flight

Pick Beacon House on both cards. Check that each card's collar arrows change only its own selection. Now choose **Pair flights**. With only the original flight, both pickers show the same clipped title. Hover to read it in full. The four vehicle arrows are unavailable and the warning asks for two different launches.

![One long flight title on both cards, unavailable arrows and the same-flight warning](single.png)

### Two independent flights

Switch to **Practice docking** to restore the defaults. Choose **Create two flights**, then **Range → Flights → End approach**. Open **Flights → Pair flights**. Click the right target collar arrow once to select **#6**, the bottom face. The preview shows **BEHIND PORT** because the two existing flights keep their positions.

![Flight 02 Plover paired with Flight 03 Beacon House with the next target collar button focused and collar 6 selected](live.png)

Choose **Plan approach → Pairing**. Check that #6 remains selected. Picking the same flight on both cards blocks control. Escape returns to the paused range.

## Repeat the checks

Run from the project root with Godot 4.7.2. The rendered run needs a desktop display.

```sh
python3 tools/check.py --suite pairing_names --phase-timeout 0 --jobs 1
python3 tools/check.py --suite pairing_names --rendered --phase-timeout 0 --jobs 1
```

The test runs the shipping scene with a temporary save. It checks Godot accessibility names and descriptions, tooltip strings, pointer and keyboard events, selection, the paused workshop snapshot and checkpoint bytes. A separate real-device check is still needed to confirm what a screen reader announces.

On `9aa3feb1`, `DOCK_DAY.names.practice.names` exposed ten empty names. The same problem appeared with existing flights. When Beacon House was the only remaining flight, the vehicle arrows silently reset its rear collar to #2. The revised controls keep #6 selected until the player uses a collar arrow.

The original scene passed 82 of 111 headless checks and 85 of 114 rendered checks. The revision passed all 111 and 114 respectively. At 1280 × 800, the practice and live captures matched the originals pixel for pixel. The single-flight capture changed only inside the four disabled vehicle arrows.
