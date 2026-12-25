# Service campaign funding

**Pending human review.** This optional example covers the funded play mode in [GAME-01 and the service offers in GAME-04](../06-campaign.md). Existing players stay in the unrestricted sandbox. The account underwrites rocket builds and tracks real missions. The game never blocks a launch because of a budget shortfall. No penalties, interest, forced asset sales, time limits on flights or mandatory contracts are proposed for activation.

## Play a season

1. Open Campaign from Program. Review the current draft and enter the opening balance in credits. The suggested 2,500 cr covers more than two immediate Kestrel builds. Open the account to include future rocket commissioning.
2. In Procurement reserve a scheduled build or launch from Shipyard for the immediate price. Advance to completion and collect a reservation to put a real ship on deck. Each order freezes its own design. Cancelling an uncollected order returns the full reserve because the yard keeps its materials. With auto enrollment on, commissioning a matching design consumes the earliest ready matching order. Collecting a specific order honors that choice.
3. Under Services accept the orbital proving flight. Cycle offers to book capsule recovery on the same vessel. The suggested durations can be changed or cleared. Use Flight to launch, advance 500 seconds, command Return and advance 4,000 seconds. Each sponsor settles its own objective. Review the evidence in Timeline and request an inspection under Accounts.
4. To experience a failure, try a short deadline or coast after ten seconds at full throttle. A missed objective returns the held award to the sponsor. Flight remains available. Draw bridge credit for the next build or finish another service. The statement shows outstanding principal separately from earnings.

Turn off auto enrollment to build independent rockets again. Already accepted contracts and paid reservations remain live. Earlier and independent vehicles are excluded from new sponsor bookings until explicitly enrolled at their original build cost, including installed lander hardware. Enrollment can recognize a previous orbital insertion for a future landing. It never credits a past service. The training scenario uses separate saves and does not provide campaign assets. This first budget does not invoice aircraft or crews.

## Illustrative terms

All prices below are original examples for evaluating tradeoffs. There are 1,000 integer milli-credits (mcr) per credit (cr). The example engine tariff exceeds the tank tariff to reflect greater manufacturing complexity. Scheduled throughput spreads assembly over a few flight minutes. Change the example catalog in `core/campaign/terms.gd` under a new save schema before shipping different terms.

| Cost | Example |
| --- | --- |
| Capsule hull | 200 mcr/kg for the yard's 700 kg pod |
| Engines and tank shells | 180 and 60 mcr/kg of installed dry hardware |
| Propellant and initial supplies | 5 mcr/kg of fuel and 250 mcr/kg of commissioned cargo |
| Immediate assembly | 35 mcr/kg of hull and stage dry hardware above standard cost |
| Scheduled assembly | 10 kg/s of dry hardware with independent supplier capacity for each order |
| Lander | 140 mcr/kg of initial dry hardware plus the propellant rate, rounded to the nearest mcr |
| Warranty | 40% of hull value, less transport at 20 mcr/kg and 1 mcr/J of hull impact energy. The rebate cannot become a charge. |
| Credit | Optional principal at zero interest with exact partial repayment from available cash |

Kestrel costs 724.100 cr scheduled over 450 s, or 881.600 cr immediately. The 920 cr orbital award alone supports another immediate flight. Procurement affects the operating account once. The existing Exchange still owns all physical goods, refills, contracts and freight revenue. A docking trial is a separate sponsorship for proving access, regardless of how much freight is sold. There is no copy of an Exchange award in this account.

Cash equals opening capital plus principal outstanding, service awards and rebates, less collected build expenses and uncollected commitments. Negative cash is an unpaid supplier balance. It remains visible and does not stop operations. Borrowing increases cash and debt equally. A warranty covers a specific physical hull once after an inspected orbital return. It pays no resale proceeds and leaves the vehicle in the fleet. A later flight may earn new independent service evidence.

| Service | Sponsor award | Suggested time | Evidence |
| --- | ---: | ---: | --- |
| Orbital proving flight | 920 cr | 900 s | First recorded Vela orbital insertion in the flight cycle |
| Capsule recovery | 240 cr | 7,200 s | Safe landing after that vessel's orbital insertion |
| Loom docking | 680 cr | 1 day | Solver lock and the actual port receipt connecting the pod to Loom |
| Brine Cut access | 1,800 cr | 1 day | Physical arrival of the tagged pod at the Skein depot |
| Orra orbital call | 2,450 cr | 240 days | Recorded parking arrival together with the station port receipt |

External sponsors reserve the full agreed amount per accepted objective. Their funding is an external contribution to this example, independent of warehouse credits. Proof is all or nothing. Repeating an active booking returns its original ID. Multiple different objectives may share a ship. A terminal landing or crash closes remaining unmet work for that flight. Expiry and cancellation release the reservation. Every service has one closure ID. Evidence received at its deadline qualifies before expiry. The funding desk uses fleet event epochs for orbit, landing, docking and Orra arrival even on a large jump. The Skein depot records whole campaign seconds at physical handover. Revision order distinguishes multiple receipts in one second.

These terms do not establish progression gates. Alternatives for human review include an unrestricted budget, negotiable sponsor prices, separate supplier inventory, real bay scheduling, a finite lender or a warranty based on measured damage. Compare a missed deadline, a failed launch and an orbital return with and without each proposal. To withdraw this example, disable enrollment and retain the independent journal with its outstanding obligations. Restore a pre-campaign checkpoint to return to the earlier save schema. No approval is implied by a passing test.

## Integration and archive

The fleet owns one `core/campaign/campaign.gd` instance. Forward `world.fund(kind, args)` to `campaign.submit(self, kind, args)`. Results have `ok`, `reason` and `id`. Call `campaign.sync(self)` after successful commissioning, lander fitting, commands, trades and clock advances after the fleet has committed its events. Synchronize before taking a checkpoint. A quiet frame does not append a record. The debt and invoice ledger never writes the market. Explicit collection calls the host's ordinary `add(design)` exactly once.

| Command | Argument array |
| --- | --- |
| start | Opening integer mcr |
| enrollment | Boolean for future rocket builds |
| order | One yard design |
| cancel_order or collect | Build reference |
| adopt or inspect | Zero-based fleet index |
| book | Topic `orbit`, `home`, `loom`, `skein` or `orra`, fleet index, absolute deadline in seconds or −1 |
| cancel | Service reference |
| loan or repay | Positive integer mcr |

The Control in `client/campaign/desk.gd` accepts `present(world)` and emits `navigate(page)`, `message(text)` and `jump(seconds)`. It reads `campaign.inspect(world)` and displays the opening choice, price components, active contracts, inspection, credit, balance graph and paged transaction history. The host owns the common clock. Time shortcuts request actual elapsed campaign seconds.

Store `campaign.snapshot()` in the fleet checkpoint. Call `campaign.restore(data, context)` on a fresh object with validated candidate `clock_s`, `ships`, `plans`, `sorties`, `logbook` and `exchange` before assigning the fleet. Older saves initialize an unopened account. Do not silently drop a missing account in an archive version that requires it. Restore replays operator actions and sparse synchronization checkpoints against the historical log and exchange revisions. It checks every generated financial record, source ID and settlement. It does not relaunch a ship or pay a second time. These consistency checks cannot authenticate an entirely rewritten history.

The Exchange's tagged integer encoding preserves exact mcr beyond the 53-bit JSON number range. Voluntary transfers check signed 64-bit representability. Scheduled completion preserves the agreed instant across JSON rounding, checked against the same binary64 precision as route handoffs. Financial entry order follows the campaign's append-only source logs. Altering the meaning of fleet event labels or part identities needs an archive migration.

Run `godot --headless -s tests/campaign.gd` for operating accounts, procurement, recovery, inclusive deadlines, interrupted flights, hostile saves, physical Moon and planet arrivals and split freight. Run `godot --headless -s tests/campaign_ui.gd` for mouse and keyboard interaction. A graphical run with `-- --preview` saves example screens under `user://`.
