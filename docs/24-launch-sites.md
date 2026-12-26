# 24 · One design, three launch sites

Take Spire to the surface of another world straight from the assembly hall. Compare its launch performance, fly from two airless bodies and leave a third copy secured at home. If you prefer to make the trip under your own power, [fly Courier out and back](20-return.md).

## Compare launch sites

Choose **Site** next to **Roll out** in either assembly bay. Each card shows gravity, pressure, air density and thrust divided by weight for the design on the bench. Pick a card to make that body the next launch site. Press **Esc** to leave without changing it.

![Site selector comparing the same Spire rocket on Vela, Skein and Orra](assets/site_selector.png)

At full throttle, the same booster gives 435.84 kN at Vela's surface and 480 kN in vacuum. Spire weighs less on Skein. Its mass and its propellant load stay the same. The bench uses static surface conditions. Actual acceleration also depends on throttle, ignition, airspeed and fuel burn. Try selecting Swift in the aircraft bay. Its jet needs air even where the runway is available.

Open **Engine sets** and compare **Deck thrust** with **Vacuum thrust**. Juniper on a 3.20 m mount reads 783.6 kN at Vela's surface and 864.0 kN on Skein. Its vacuum rating stays 864.0 kN on both worlds. The **Vacuum Δv** beside the vehicle uses the installed hardware and fuel. Open **Flight estimates** to see how each stage performs at the selected site.

## Fly two copies of Spire

1. Start a fresh sandbox. In the vertical bay, leave Spire and Vela selected. Choose **Roll out**, then **Secure**. While paused, enter `623.125` seconds and choose **Advance**. Leave this rocket in place.
2. Return to **Assembly**, choose **Site → Skein** and save. You can quit and restore now. The range still shows the vehicle on Vela. Open **Assembly** again to see the site for the next launch.
3. Choose **Roll out**. Set the target to `120` km. Activate **Stage 0**, then select **Guide to orbit**. Watch the first firing, coast to the high point and let guidance complete the insertion. Press **M** to see the orbit around Skein.
4. Go back to **Assembly**. Choose **Site → Orra** and repeat step 3. Check the name of the central body on the map. Selecting a new site never sends an earlier vehicle there.
5. Open **Flights** and select each launch in turn. The first is secured on Vela. The next two remain in separate orbits. **Save** records every vehicle and your choice for the next rollout. **Load backup** opens the preceding checkpoint.

![Local map showing Spire in the nearly circular orbit around Skein](assets/site_skein_orbit.png)

## Compare the flights

The [reproducible player journey](../tests/flightline/site_day.gd) pauses at ignition and uses exact advances. On each airless launch, it saves after 12.03125 s with the motor firing. A fresh game process resumes the flight and advances 1,987.96875 s for Skein or 2,487.96875 s for Orra. When both insertions are complete the range clock reads 5,123.125 s.

| Launch | Age at the final check | Result | Propellant after insertion |
| --- | ---: | --- | ---: |
| Vela | 5,123.125 s | Secured on the ground | No burn |
| Skein | 4,500 s | 120.022 km low and high | 18,749.02 kg |
| Orra | 2,500 s | 119.937 km low and high | 16,373.02 kg |

![The same design orbiting Orra after the second powered restart](assets/site_orra_orbit.png)

The orbit heights in this example are measured from each body's reference sphere and rounded to the nearest metre. These are results for one design, target and staging sequence. You can choose other hardware and targets.

Each world in this edition has a reference point. [Choose a different pad, runway or launch bearing](26-geographic-launches.md) from either assembly bay. The [site and save proposal](proposals/launch-sites.md) describes the interface for future catalog editions and the [time proposal](proposals/site-time.md) explains how ships launched at different times see the same rotating surface.
