# A shared program for Vela

**Human review pending.** These settings describe example vehicles, records and controls. They introduce no general aircraft limit, maximum fleet size, experience requirement, construction cost, new play deadline or permanent failure policy. The project owner can review the aircraft, communication and testing choices independently.

## One clock and interruptible jumps

An aircraft uses local east, north and up coordinates in metres. A launch or expedition follows the global program epoch. Each vehicle records the epoch when it entered service. Its own lifetime and the program epoch describe the same elapsed interval. A plane flown with the stick steps once in its cockpit. The fleet then advances everything else by that same duration. On another screen the fleet advances all aircraft. Open the airfield to locate or switch to one. The local terrain drawings share deck geometry with the aircraft.

A guided stop can engage physical deck restraints or a mooring. The sea flight example starts with that assistance on. Players can change this in Drills or release the craft. Suspended aircraft age without a propulsion burn or motion relative to their support. A free aircraft still needs individual flight steps. During a long jump the program yields to the display between groups of ticks and accepts Pause here, Space, Escape or Enter. This scheduling interval is a responsiveness choice inherited from the cockpit. It never truncates the requested travel. Finishing early leaves every vehicle at the new epoch. Another jump starts there. Aircraft and spacecraft cameras suspend their own input behind the pause control.

The [aviation](aviation.md), [camera](air-art.md), [pilot](air-cockpit.md), [assembly](bay.md) and [radio](relay.md) records discuss the individual models. Change the assistance or compare a manually secured plane in an otherwise identical session. A future alternative could schedule a planned landing without rendering an active aircraft. Such a shortcut would have to conserve the actual fuel, landing and custody outcomes.

## Flight deck and rescue

The example uses a Petrel floatplane at Cairn. The two other decks are Shoal and Alder. Each starts with 6,000 credits, no stock and no workshop charge. The uncrewed rescue tender starts with no cash. Choose another load, departure and destination on the airfield page. A new plane's payload is entered once as commissioned stock. The example survey lot weighs 500 kg. The suggested shipment pays 3 thousandths of a credit per gram. Manage cargo exposes a different price, amount, deadline and recipient. Unloading or accepting part of the lot changes physical mass and leaves the rest aboard. A refill uses real inventory. These parameters provide a reproducible round trip. They do not model construction costs or define a funded campaign.

A handover uses contact geometry at the current pose. A drifting plane at sea has no dock. Recover transfers free cargo into the tender and refunds open reservations on that aircraft. The transaction is rehearsed on a copy of the replayed exchange so a failed handover leaves the original stock, escrow and airframe alone. Hardware jettison removes the test equipment and preserves the consignment. New approaches to salvage, payment or return of the tender would need a separate model. To reverse these examples, retain the previous program archive and omit the extra demonstration ports and airfield UI.

## Checkpoints

The v4 program holds an air wing, the original island markets, a power and radio record and the existing vehicles and historical logs. Save import resolves a new world before replacing the one in play. It checks each aircraft's deck frame, elapsed flight time, commissioning receipt, mass, sale and rescue quantities, last receiving deck and actual location. An unload receipt identifies how many grams moved even when the request meant all remaining free cargo. Physical commissioning data can differ from a later refill.

The v1, v2 and v3 importers preserve the existing space missions, inventory and anonymous surveys. A new survey can supply an observation linked to its carrier, site measurement and epoch. Import requires the corresponding radio event. A legacy survey cannot silently claim a specific carrier for which no such record exists. Numeric and structural checks detect inconsistent records. They cannot authenticate a wholly rewritten archive. Keep a separate copy before reverting to a build that predates v4.

## Evidence and scheduling

Run `python3 tools/check.py --suite mission` for the mixed flight across five processes. Use `--suite bay_flight` for a launch, restore and recovery after a 3D edit. The complete verification also covers power interruptions, the rescue tender, flight controls, two histories of commissioning and a failed restore with a usable live program. The packaged self-test restores again after delivery at Shoal.

The [runner](../../tools/check.py) accepts an optional worker count and an override for the inherited 45 s process watchdog, including no watchdog. Existing serial execution is the default. Concurrent processes can contend for CPU, memory and graphics. Record the setting with any measurement. The checks still inspect every case and require all phases of each journey. A failed phase keeps its log and does not erase the other evidence. There is no new machine-speed threshold. To compare against prior runs use the serial default.

The hosted runs use the runner service’s job timeout. A per-process watchdog on software-rendered scenes can report a failed flight simply because another process is drawing. Hosted jobs therefore select `--phase-timeout 0` and preserve every timing, assertion and frame check. Contributors can still set their own diagnostic timeout.
