# Hardware on the books and in flight

**Pending human review.** M5-07 combines the optional [funded campaign](funding.md), [structural editor](structures.md) and [flight recovery panel](separation.md). It introduces no compulsory enrollment, payroll, part count or launch restriction.

The yard plan remains the original purchase record. A stage owns motors, tanks, linked parts and an initial fuel quantity. The optional invoice uses the existing engine rate for powered outboard dry mass, tank rate for extra tank shells and hull rate for other dry hardware. Resolved fuel and assembly mass already include mounted hardware. A component's link membership and fitting position survive in the receipt. An identical name on a different craft does not consume a reservation for the first one.

## The worked example

Two Sprit boosters add 480 kg of dry hardware and 3,000 kg of propellant to Kestrel. The example account reserves 825.5 credits for the scheduled assembly. A matching build leaves the committed balance when collected. The orbit and safe-return sponsors pay 920 and 240 credits against distinct recorded events. Freight payments and the hull inspection remain separately identifiable.

The player can launch earlier, omit guidance, change the payload or use different hardware. For the crewed test, release at 60 s leaves about 797 kg of fuel per booster. Both hit water at about 11.77 m/s. At 80 s the remaining fuel is about 563 kg each and a speed around 10.39 m/s results in two recoveries. These are measurements from two configurations of the same experiment. Neither time is a condition for launch or release.

Each release is a physical split. Unpowered hardware keeps advancing after a carrier enters orbit, joins another vessel or lands. The common clock advances a detached object only once per interval, including during remote operations. The example warranty covers the capsule. There is no automatic invoice credit for a falling stage, and no market sale merely because the piece survived.

## Reproduce the evidence

Use `python3 tools/check.py --suite funded_flight --rendered` for the five-process story, `--suite agency` for the early and late release comparison, and `--suite lab_integration` for a funded instrument flight to Skein. The latter cross-checks the exchange, shipyard, science and sponsor histories. The v6 host upgrades pre-v6 files with an unopened service account. It replays the v6 record against the vehicle and market logs before replacing a live program.
