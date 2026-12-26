# Launch sites in the workshop

**Pending human review.** This is a readout and a choice of origin for future flights. It adds no site eligibility rule, required performance threshold or launch lock. The available sites come from the host.

## Choosing the next launch

In either bay, choose **Site** next to **Roll out**. The selected site is marked in words and by color. Every card previews the vehicle on the bench at the same pressure, density and gravity that the session supplies for that location. A thrust or engine warning leaves **Roll out** available. Open a card with Enter, use Tab to move among choices or press Escape to return without selecting. **Roll out** still begins a flight in one click.

Selecting a new site preserves the title, design, edit history, library, catalog filters and pending attachment. It neither launches the craft nor moves an existing flight. Changing bays keeps the choice. The site belongs to the workshop checkpoint. Recalling a blueprint changes the hardware while retaining the workshop's launch site.

## Integration

The [builder](../../client/drafting/builder.gd) accepts `set_sites(options, selected)`. Both inputs are detached from the session. Each entry supplies a `key` with `system_id`, `version` and `body_id`, plus `label`, `gravity_mps2`, `pressure_pa` and `density_kg_m3`. Repeated labels are distinguished by identity. The builder emits a copy of the key through `site_requested(key)`. The host calls `select_site(key)` and presents the result of `sites()` and `launch_site()` again, including after a declined request. A rejection keeps the previous selection and exposes the session's reason.

The host adapter in [sandbox main](../../client/sandbox/main.gd) uses the [Workshop](../../core/flightline/workshop.gd) site API. Hosts without launch-site data can continue to use `present(library)` alone. With no sites the header and estimates retain their previous defaults. No site or atmosphere data is inserted in the blueprint. Launch still uses the host's authoritative selection.

## Reading a comparison

[Review.inspect](../../core/drafting/review.gd) accepts a fourth optional argument, local gravitational acceleration in m/s². Its previous pressure, density and gravity defaults remain unchanged. For each stage the resolver recalculates mass and available engines after detachment and uses the existing feed and engine models for static conditions. The first cutoff is the first limiting feed depletion in that stage.

The ratio is the signed forward thrust divided by the stage mass times local gravity. For a vertical stack the initial net acceleration is forward thrust divided by mass, less gravity. The ratio is undefined at zero weight, shown as a dash. For aircraft the ratio compares thrust with weight and does not predict takeoff lift. The ideal Δv calculation assumes a fixed atmosphere for all events. It excludes drag and gravity losses, changing speed and pressure, spool-up and flight guidance.

[Site readings](../../client/drafting/sites.gd) also supply the current static conditions for engine rows, sets and specifications. In the hosted workshop, a row marked **at deck** reports its local static rating. An engine's rated vacuum thrust can be higher. A jet without air shows zero static thrust. The selected location appears on **Engine sets**, **Flight estimates** and the **Propellants** forecast. The grid shares a unit label above its numeric cells. Each accessible button name includes that unit and its rating. Tests compare Cinderleaf, Juniper and Sundew at sea level and in vacuum. Changing the site keeps the separate vacuum budget fixed while the full-throttle deck projection uses the selected site.

## Verification

Run the [site journey](../../tests/drafting/site.gd) on Godot 4.7.2.

```sh
python3 tools/check.py --suite site_ui --phase-timeout 0
python3 tools/check.py --suite site_ui --rendered --phase-timeout 0
```

The journey exercises pointer and keyboard input, an unchanged host after a declined request, duplicate labels, pagination, a weightless fixture, pending placement, real rocket motors and an aircraft. It checks the header for overlap and captures the chooser, workshop and estimates. In its synthetic comparison the same 30,278 kg rocket produces 435.84 kN and a ratio of 1.54 under the original conditions. In vacuum at 1.5 m/s² the figures become 480 kN and 10.57. The results are static engineering estimates. No particular atmosphere or gravity is required to use the control.
