# Loom observation camera

**Pending human review.** This is a visual proposal for the orbital approach. It adds no docking restrictions, physics rules or new verification gate.

## Read the view

The mint cross represents the chaser's axis. The amber mark and brackets track the target port. An edge chevron appears if the target leaves the instrument area. Positive radial displacement means the chaser is above the port, so the port appears below the cross when aligned. The view switches to the joined vehicles only when the controller reports a lock. A missed approach changes the lamp colour and status. The controller owns alignment, capture, fuel, release and contact timing.

The renderer receives the two vehicle snapshots and the port telemetry through `present(telemetry, vessel, destination)`. A station uses `design.station_id = "loom"`. An older unpropelled fixture with no identifier is displayed as Loom. A staged craft named Loom still appears as a vehicle. The model uses the surviving stages of a vehicle and the same visual tank proportions as the launch view.

## Display assumptions

- The camera is set 5.85 m behind the chaser's contact plane. Optical magnification varies with axial distance to keep the target readable at one kilometre. The narrowest view is one degree. The projected centre uses the actual signed axial distance, radial offset, selected side and angular error. The bracket size is adjusted for readability. Use the instrument values for distance and alignment decisions.
- The observatory's trusses, radiators, pressure vessels, docking collar and deployed arrays are visual designs. The exterior view seats the two illustrated adapters together. Clearance, collision geometry and mechanical loads need a separate model. The projected cloud deck, orbital light direction and star field are scenic. Navigation and power calculations must use their own authoritative data.
- Compare this variable field of view with fixed optics and manual zoom before choosing a production instrument. The variable view improves acquisition but changes apparent closing speed. Disabling it or removing the renderer leaves the controller, saves and fleet unchanged.

Run `godot --headless -s tests/station.gd` for coordinate, attitude, identity, staging and handoff checks. With a display, run `godot --audio-driver Dummy -s tests/station.gd` to capture acquisition, closing, soft capture, a locked vessel and a peer docking under `reports/loom-*.png`. Inspect the station behind the actual port panel during a guided transfer. The image checks look for illuminated and warm hardware within the central cockpit area.
