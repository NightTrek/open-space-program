# Cryogenic launch and transfer stages

**Human review pending for M9-08.** These are original, adjustable examples for Open Orbit. They extend [the separate-feed model](propulsion.md). Names, balance, performance and presentation remain open for review. There is no proposed restriction on ignition count, vehicle size, mission length, destination or choice of parts.

## Hardware

Each family has 1.25, 1.60, 2.25, 3.20 and 4.80 metre mounts. A matching pair of full tanks supplies a complete load. The five oxygen tanks carry 600, 1,800, 6,000, 21,600 and 72,000 kg in that order. The three smaller sizes are the same parts available with Cinderleaf and Highwind. Any size works through a connected, enabled outlet. The existing sealed hydrogen and methane packs remain available to their original engines. Their oxidizer stays inside the pack's own metered supply.

| Motor | Loads by mass | Role in the example | Vacuum exhaust speed | Part load loss coefficient |
| --- | --- | --- | --- | --- |
| Sundew | 1 liquid hydrogen to 6 oxygen | Long burns in thin air or vacuum | 4,440 to 4,550 m/s | 0.128 |
| Juniper | 1 liquid methane to 3.2 oxygen | Lift off with a heavy stack or carry a compact transfer stage | 3,520 to 3,620 m/s | 0.068 |

The game uses 70.8 kg/m³ for liquid hydrogen and 423 kg/m³ for liquid methane to show nominal occupied volumes. The larger hydrogen tank reflects its lower density. Insulation is part of the stated dry mass and dimensions. Stores retain their loaded inventory indefinitely while the engine is off. There is no thermal loss model or hidden time limit. Mount, dry mass, full load, spool, gimbal, pressure and length data live in `core/parts/cryogenic.gd`. The two families use the same pressure and integrated partial-throttle model as the other separate feeds. The cycle names describe appearance and performance choices for a game.

## Example vehicle

Start a vertical rocket with a Wayfinder pod. Attach a Hydrogen 225, Oxygen 225 and Sundew 225 below it. Set the Sundew to stage 1. Attach a Fallow 320 collar on stage 1 and place a Methane 320, Oxygen 320 and Juniper 320 below it on stage 0. The collar isolates the fuel supplies and leaves with the booster. Use full tanks. Roll out and use **Guide to orbit** at the default 150 km altitude.

In an example run the 39,687.91 kg stack reached a 149.92 by 150.04 km orbit at T+409.69 s. About 802.23 kg of hydrogen and 4,813.41 kg of oxygen remained. With 180 kN in vacuum the upper stage could begin another burn at 24.26 m/s². Its ideal velocity budget was 6,361.67 m/s before attitude changes, partial throttle and gravity. These measurements describe this one design. They do not guarantee that any route is feasible.

Run `python3 tools/check.py --suite cryogenic` for component compatibility, rated performance, cold start, conservation and continuation checks. The inputs are deterministic and require no random seed. A rollback could hide the additional sets in the workshop while preserving their definitions for saved flights. Deleting their catalogue IDs would prevent older builds from reading new designs that use them. Existing saves retain their schema, part IDs, fill fractions and mass records.
