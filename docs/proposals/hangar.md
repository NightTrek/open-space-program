# Shipyard assumptions for human review

This prototype asks whether a small vehicle catalog makes it easy to predict how a hardware change affects launch. All balance values below are provisional. The two example designs illustrate the trade between a light two-stage carrier and a three-stage carrier with a heavier payload.

## Physical model

The editor shows Vela surface thrust-to-weight using 9.375 m/s². A stage's ignition mass includes the pod, its freight, that stage and every later stage. Burnout removes only that stage's fuel. The dry stage separates before the next stage ignites. Each stage has its own tank and engine, with no cross-feed.

For constant effective exhaust speed, ideal Δv is exhaust speed times the natural logarithm of ignition mass divided by burnout mass. Burn time at full throttle is fuel mass times exhaust speed divided by thrust. These estimates omit drag, steering and gravity losses. Deck TWR for an upper stage compares against the same surface gravity for consistency. Its actual TWR in flight depends on altitude and remaining mass.

The pod weighs 700 kg before freight. It carries a recovery canopy with a nominal area of 400 m². Empty, filters, survey array and relay loads add 0, 200, 500 and 1,400 kg respectively. The recovery hardware is included in pod mass. A cargo switch changes mass and keeps canopy area unchanged.

| Tank | Dry kg | Fuel kg | Area m² |
| --- | ---: | ---: | ---: |
| Flask | 180 | 1,800 | 2 |
| Drum | 520 | 5,700 | 4 |
| Cask | 1,800 | 20,000 | 8 |
| Cistern | 2,700 | 30,000 | 10 |

| Engine | Dry kg | Thrust kN | Effective exhaust m/s |
| --- | ---: | ---: | ---: |
| Wren | 120 | 39 | 3,650 |
| Kite | 280 | 105 | 3,500 |
| Towline | 1,200 | 480 | 3,200 |
| Anchor | 1,850 | 760 | 3,000 |

Stage dry mass combines the two dry masses. The tank supplies the reference frontal area. The drawing is schematic. Its apparent widths, nozzle count, stabilizers and coupling gaps have no separate effect on dynamics.

## What the editor does

Use **New** for a bare pod, or load **Kestrel** or **Petrel**. Rename the vehicle by editing its title. Select a stage in the firing order or click the vehicle, then use the arrows to change hardware. A new stage sits above the selected stage and fires later. **Earlier** and **Later** move the selected hardware together. **Separate** opens a cutaway view without changing flight configuration. Undo and redo retain the selected assembly. Launch sends an independent design copy. The shell handles Save and Restore.

A bare pod is an editable, saveable design. Launch has no engine to ignite until a stage is fitted. This is the only equipment prerequisite for the ignition action. Even a low-thrust stack can be submitted. Its warning reports that at full power thrust is at or below surface weight. Paging shows four rows at a time and does not limit the stage count.

The `yard/1` record contains the name, catalog IDs, serials, firing order and resolved physical fields. Validation checks consistency before replacing a draft. Unsupported revisions, unrecognized parts, duplicate stage identities or data mismatched to the declared catalog cannot be reliably reconstructed by this editor. A future catalog change needs a revision or migration. The shell should retain the original file when a restore fails.

## Decisions awaiting review

- Do these four tanks, four engines and four cargo choices lead to useful decisions in flight? Compare a heavy payload and a smaller engine with the same guidance profile.
- Is a common recovery canopy appropriate across all payloads? Check landing speeds before adding any mass-dependent equipment requirement.
- Should adapter mass, articulation, structural checks or recovery costs enter the next design revision? The prototype imposes no adapter, budget, atmospheric-rating, part-count or program-progression restriction.
- Would larger vessels benefit from a searchable stage navigator and a persistent library of named designs? A saved design currently preserves its parts and order. The undo stack and cutaway are local editing state.

## Reproduction

Run `godot --headless -s tests/yard.gd` from the project root. The independent Kestrel reference is 30,400 kg, 8,580.419 m/s ideal Δv and 1.684 surface TWR. Petrel is 32,800 kg, 8,938.900 m/s and 1.561. The suite also exercises live pointer and keyboard input, component changes, reordering, undo branches, new designs, invalid restore, paging and isolation of launched copies.
