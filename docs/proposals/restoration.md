# Campaign restoration across six generations

**Pending human review.** This extraction keeps the existing campaign formats, checks and public calls. It proposes no new gameplay restrictions. The independent vehicle range uses a separate archive.

## Ownership and the commit point

`Fleet.snapshot()` synchronizes the crew and campaign as before. `core/persistence/record.gd` collects detached component snapshots and validates the incoming envelope, common clock, per-ship columns, event times and field chronology. The caller retains its input tree. File selection, backups and the exact numeric encoding remain in their existing layers.

`migration.gd` identifies the sections present in each generation and prepares the station, market and airfields. Known sections belonging to a later generation make a version tag inconsistent. An older campaign without those sections receives its original defaults. Migration preserves the market's receipt order, including each early vehicle's initial commission and movement before the next vehicle is registered.

`carriers.gd` restores each vessel against its original commission and current physical payload. It reconnects the lander to the shared site and reconciles samples, rovers and beacons across the group. It resolves docking partners in a second pass so a target can occur later in the file. The maneuver queue, route and approach controller keep their own validation rules.

`assembler.gd` builds an isolated host of the same fleet type. The roster supplies carried mass before restoring vehicles. The later location and timetable checks see all vehicles, queues, joints, ports, people and flight logs together. The funding ledger replays last against the candidate history. Only a successful candidate refreshes its telemetry and reaches the assignment block in `Fleet.restore(data)`. No live callback, I/O or further validation runs during adoption. The simulation's single writer owns this operation.

A failed read returns `false`. A successful read replaces the domain objects and clears the transient pilot notice. Consumers holding references to an old aircraft or controller should rebind after success. An invalid read preserves those same references and the notice.

## Historical evidence

The fixtures below contain synthetic game state written with Godot 4.7.2. The historical files come from the corresponding writers. Version 6 is assembled through public commands by the test. No production saves or network services are involved.

| Version | Source | Checkpoint |
| --- | --- | --- |
| 1 | `0f85393`, `tests/fixtures/restoration/v1.json` | Default vehicle launched, 2.125 s |
| 2 | `77b2865`, `tests/fixtures/restoration/v2.json` | Launch at zero, add Relay on deck at 40.25 s |
| 3 | `0e14378`, `tests/fixtures/restoration/v3.json` | Coast after orbital insertion, 530.75 s |
| 4 | Existing `tests/fixtures/vela-fleet-4.json` | Active airplane, launch and trade escrow at 48.5 s |
| 5 | `6b253eb`, `tests/fixtures/restoration/v5.json` | Commission a plane, board Nara as carrier pilot and launch, 7.3125 s |
| 6 | `tests/restoration.gd` | Open funding, crew the launch, delegate an aircraft supply service and advance 61.125 s then 0.1 s |

Run `godot --headless -s tests/restoration.gd`. The deterministic checks exercise migration, a second exact save, continuation over a partial tick, ownership of mutable data, contested berths and failure after each major stage of validation. The final rollback case adds an unearned statement to the funding ledger. In addition to comparing serialized state, the checks compare live references, including the scheduled airframe and maneuver queue.

During extraction, an independent comparison used the same six checkpoints with the original reader at `d853e07` and the extracted reader. It compared sorted exact wire output after migration, reloading, and successive advances of 0.1375, 140 and 450 seconds. It also checked the return value for a copy with each top-level field individually removed. All 123 rows matched byte for byte. Historical fixtures should remain unchanged as later writers evolve.
