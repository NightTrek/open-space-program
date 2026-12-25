# 15 · Two fuels on the way to orbit

Waypost carries a propane upper stage above an ethanol booster. Both motors burn oxygen, but the collar keeps their supplies separate. Building it is a useful way to see why a rocket can stop thrusting while the instruments still report propellant aboard.

## Choose a motor

Start with **New rocket** in the vertical bay. Name the design Waypost and install a Wayfinder pod. Click **Engine sets** in the parts catalog. Pick a motor size to show its fuel tank, oxidizer tank and engine in assembly order. You can change each selection and fill independently. **Browse all parts** clears the filter.

![Engine sets showing both propellants and deck thrust for each diameter](assets/propellant_sets.png)

| Engine | Fuel | Oxidizer | Oxidizer for 1 kg of fuel | Mount options |
| --- | --- | --- | ---: | --- |
| Bellvine | Ethanol | Nitrous oxide | 4.5 kg | 1.25, 1.60 m |
| Cinderleaf | Ethanol | Liquid oxygen | 1.5 kg | 1.25, 1.60, 2.25 m |
| Highwind | Propane | Liquid oxygen | 3 kg | 1.25, 1.60, 2.25 m |

**Specs** shows each engine's deck and vacuum performance, response time and mass flow. The matched sizes provide the right ratio when filled. The flight computer also handles mixed sizes, uneven fills and several engines sharing a tank. To connect two stages before release, try a Flume collar. A Fallow collar isolates the feeds even before release. Older integrated packs still work with their original engines.

![From left to right, the short Bellvine, steel Cinderleaf and tall Highwind nozzle and pump assemblies](assets/paired_motors.png)

Read the tank bands before you fly. ETH marks ethanol, PRO marks propane, LOX marks liquid oxygen and N2O marks nitrous oxide. Each label is also available in the catalog and the flight instruments.

![The four tank bands and their letter markings in the assembly hall](assets/paired_stripes.png)

## Assemble Waypost

Use **Below** to attach each new part to the last part installed. Leave the tanks full. Stage numbers tell the flight computer which events to fire together. Stage 0 fires first.

| From the nose down | Part | Event |
| ---: | --- | --- |
| 1 | Wayfinder | Command |
| 2 | Propane 160 | Upper fuel |
| 3 | Oxygen 160 | Upper oxidizer |
| 4 | Highwind 160 | Stage 1 |
| 5 | Fallow 225 | Stage 1 |
| 6 | Ethanol 225 | Booster fuel |
| 7 | Oxygen 225 | Booster oxidizer |
| 8 | Cinderleaf 225 | Stage 0 |

1. Select the 1.60 m Highwind set and attach its three parts. With the engine selected, open **Stages** and move it one stage later.
2. Return to **Attach**, clear the filter and add the Fallow 225 at stage 1. Select the 2.25 m Cinderleaf set. Add its three parts with the lower motor at stage 0.
3. Click **Fit**. The design should weigh about 14.71 t including 4,000 kg of ethanol, 600 kg of propane and 7,800 kg of oxygen. Open **Flight estimates → Propellants** and step through the two events. At full flow the lower stage has 100 seconds of mixture and the upper stage has 50 seconds. Throttle changes and startup affect the elapsed burn time.

![Waypost assembled nose up above the turntable with both stages installed](assets/paired_stack.png)

## Fly and verify both stages

Press **Roll out** and choose **Guide to orbit** with the 150 km target. Pause and advance 105 seconds. The Cinderleaf and its tanks should have separated. Open **Sensors → Propellants** on the active craft. Highwind draws propane and oxygen while the discarded stage travels independently. Advance another 500 seconds. The reference flight established a 147.71 by 148.42 km orbit with 929.01 kg left in the upper stage.

Try a burn of your own. With the clock paused at T+605 s, open the [burn planner](14-maneuvers.md) with **N**. Enter T+680 s, 40 m/s tangential, zero outward and 9 m/s normal. Choose **Apply**, set a 100 s forecast and press **Rehearse**. The vector length is 41 m/s. The quick estimate used 24.96 kg. The rehearsal needed 27.92 kg because the real engine takes time to respond and loses efficiency at partial throttle.

Arm the schedule, choose **To next burn**, advance through ignition and look under **Results**. The reference flight spent 27.92 kg, including the part flown after saving and restoring during the burn. Its new orbit ranged from 148.17 to 225.54 km.

![Waypost's completed burn and measured delivered velocity change in the planner](assets/paired_receipt.png)

## Diagnose a stopped engine

Build Daybreak from a Wayfinder and a single 1.60 m Cinderleaf set. Select Ethanol 160, open **Adjust** and set the fill to 50%. Leave Oxygen 160 full. The motor can use 600 kg of ethanol and 900 kg of oxygen. Command full throttle and stage. After cutoff the vehicle still carries the other 900 kg of oxygen.

![The Cinderleaf reports a missing ethanol supply while the oxygen tank is half full](assets/propellant_starvation.png)

**All stores** includes every tank still attached. Selecting a motor shows just the supplies it can reach. If the total looks healthy and a motor reports a shortage, inspect the species, the individual tank switches and any release collars between the tank and motor. Changing only the throttle cannot replace a missing ingredient.

## Reproduce the flights

```sh
python3 tools/check.py --suite propulsion
python3 tools/check.py --suite propellant_day --rendered
python3 tools/check.py --suite paired_orbit --rendered
python3 tools/check.py --suite paired_burn
python3 tools/check.py --suite paired_geometry --rendered
```

The two rendered journeys use the production sandbox and resume workshops across fresh processes. The other checks compare the solver with independently calculated mass, impulse and depletion times. The [propulsion review record](proposals/propulsion.md) explains the example ratings, pressure interpolation, spool model, routing assumptions and unmodeled effects such as boil-off and slosh. Estimates here are observations from particular flights. They impose no construction or performance limits.
