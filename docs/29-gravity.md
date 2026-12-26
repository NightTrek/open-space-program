# 29 · Compare gravity along a transfer

A flight plan can pass one test and fail another. In this example the scheduled flight reaches a stable orbit around Skein. An instantaneous departure followed by an unpowered coast under the attraction of both worlds reaches the moon's surface. Use **Gravity study** to see where the trajectories diverge.

## Start with a proposed transfer

Roll out Spire from Vela's default site. Use **Guide to orbit**, pause and advance to T+420 s. Open **Map → Open atlas**. Select Skein and choose **Transfer → Find transfer window** with a 120 km capture altitude. Leave the offer on screen.

![A two-burn proposal for Skein, before scheduling anything](assets/gravity_entry.png)

Choose **Gravity study** in the top bar. The study opens on a copy of the forecast. On this plan the start is just after the proposed departure impulse, 3,082.805 s from the forecast epoch. The study covers the next 5,931.228 s. With no proposed impulse it starts from the beginning of the forecast. The selected body supplies the origin for the plot. A ship selected as a rendezvous target has no gravity source in this model.

## Read the three tracks

| Track | What changes during the study |
| --- | --- |
| Selected gravity | Vela and Skein both act throughout this coast. **Bodies** also lets you include the star and Orra. |
| Primary only | The same initial position and adjusted velocity evolve under the starting primary alone. |
| Atlas forecast | The original trajectory retains its own commands and changes of primary. Edits in the study leave it untouched. |

**Close pass** frames the event. **Full path** fits the entire flight relative to the moving target. **Altitude** plots height above the reference sphere against time since the start of the study. Drag the time slider or step through readings. **Go to event** returns to the measured closest approach or the contact that stopped the coast. The difference button changes which track supplies the reference for the position and velocity differences.

![The selected sources bring the hypothetical coast to the reference surface](assets/gravity_contact.png)

At +5,003.243 s after departure the selected-gravity solution reaches Skein's reference sphere. The atlas proposal is still about 348.008 km above that sphere. The primary-only coast is about 393.056 km above it. Those heights refer to the **same instant**. A surface contact ends the study. A possible contact or nearest endpoint needs more investigation before calling it a flyby.

## Change one variable

Enter **−10** in **Forward** and choose **Compare**. The first two tracks now start with 10 m/s less forward speed. The atlas track retains its original departure. The selected-gravity trajectory passes 112.417 km above Skein at about +5,482.741 s.

![Reducing the assumed departure speed changes the contact into a flyby](assets/gravity_flyby.png)

Try reducing the sample count to two under **Accuracy**. The plot becomes sparse. The measured turning time and altitude still come from the trajectory solver. Enable the two remaining sources under **Bodies** and repeat. In this example the closest altitude becomes 112.395 km, about 22 m lower.

The test treats the ship as a particle. Body paths are prescribed. The calculation includes the acceleration of the starting reference frame and checks the selected spherical surfaces. It omits thrust, drag, terrain and feedback on the motion of the planets. The error display estimates numerical integration error under those assumptions. It cannot certify the safety of a landing or the accuracy of the assumed body motion.

## Aim for a particular flyby

Choose **Reset** to return to the two-body selection of Vela and Skein. Open **Aim a flyby**. The question here is which departure velocity puts the first low point **120 km** above Skein.

1. Choose **Forward**. Enter **−14** and **0** m/s for the low and high ends, with **2** intervals. The search starts with both ends and the middle. It can try more values where the readings suggest a match.
2. Enter **120** km for the altitude, **0.1** m for the maximum miss and **0.000001** m/s for the stop width. Choose **Search**. A narrow speed interval alone cannot qualify a result. The miss and its numerical uncertainty must fit together inside the altitude allowance.
3. Pick a trial on the chart or in the table. The cross below the chart marks a collision. It provides no measured turning height. Choose **Go to match** to return to the selected solution.

![Ten measured departures, including a contact at zero offset and a match near minus 10.38 metres per second](assets/aim_solved.png)

Here the tenth trial replaces the forward offset with **−10.382643686 m/s**. The first low point is 119,999.949 m at +5,491.393 s after departure. The estimated numerical uncertainty is about 8 mm. This precision belongs to the calculation and its chosen gravity sources. Changing the included bodies changes the answer.

Choose **Preview in Gravity** and **Altitude**. The preview retains the computed component at full precision. Inspect the rest of the coast for another pass or a later contact. A matching first pass can still end in a collision. If the instrument reports gaps or a goal outside the sampled range, try a wider span or more intervals. A finite search can miss solutions.

![The selected coast reaches 120 km while the other tracks follow their own paths](assets/aim_height.png)

The preview changes one component of the study. It leaves the original proposal, vehicle and fuel untouched. A flyby at 120 km still needs a capture burn to stay in orbit.

## Compare to the flight that actually runs

Choose **Reset**, then **‹ Atlas**. The proposal and time pin are unchanged. Choose **Fly rehearsal** to account for the hardware and the finite duration of its firings. Review the burns, use the pair and arm them if you want to fly them.

![Flight map at the time of the diagnostic contact](assets/gravity_witness.png)

At T+8,506.048 s the powered rehearsal puts the ship 357,492.68 m above Skein. The live solver reads 357,495.00 m at the last integrated tick. The difference is 2.33 m, less than one tick of travel. The ship goes on to a 120.129 × 120.147 km orbit with 1,290.17 kg remaining. The flight follows the current range model, which switches the dominant gravity source at a crossing. Neither the comparison nor its hypothetical departure edits replace that model.

## Reproduce the checks

Run `python3 tools/check.py --suite gravity_day --rendered --phase-timeout 0` for the four-session sandbox journey. It saves the armed plan, restores during a firing, checks the predicted contact time on the live map, completes capture and reopens both checkpoint generations. The flight clock, armed plan and fuel are compared before and after the study. Use `gravity_ui` for changing ships and hiding the panel while workers run, `reading_input` for numeric edits and `comparison_guards` for identity and cancellation tests.

The [coast solver](proposals/restricted-coast.md), [forecast comparison](proposals/coast-comparison.md) and [instrument](proposals/perturbation.md) describe the checks, error estimates and open choices for human review.

Run `python3 tools/check.py --suite aim_day --rendered --phase-timeout 0` for the flight to the search, a refused fractional interval count, a measured match, its full-precision preview and a return to the original proposal. `aim_precision` covers contacts and the distinction between first and later passes.
