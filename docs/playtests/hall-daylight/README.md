# Daylight at Vela 03

Start a fresh sandbox. In **Vertical bay**, follow the yellow lanes past Spire to the twin masts on the apron. Look for the crane hook to the right of the capsule.

![Spire and its connector guides on the turntable, with the sea behind the open door.](hall_spire.png)

## Look around

Drag right and slightly down. Watch the near doorpost move past the masts. Click Cask, the large lower tank, to inspect its connectors. Right-drag to pan, scroll to zoom and choose **Fit** to reset the camera.

![Spire viewed from the other side of the apron. A tug sits beside the yellow lane, clear of the connector guides.](hall_angle.png)

Click the small dot opposite **Z** on the compass. The door and apron cut away together. Click the dot opposite **Y** to look up into the nozzle. Choose **Fit**, then **Y** to look down. Zoom out until the roof clears your view.

## Check both workshops

Open **Flight centre**. Spire appears without editing guides next to Swift. Choose **Vertical bay** to return to the workshop.

![Flight centre with Spire in the vertical hall and Swift in the aircraft hangar.](hall_thumbnail.png)

Switch to **Aircraft bay** and back. Choose **New rocket** to see the empty turntable. **Roll out** is disabled on the empty bench.

![Empty turntable, deck markings and paired service masts on the floating apron.](hall_empty.png)

## How the view works

The doorway, apron, tugs and masts are 3D scenery. Clicking them leaves the selection alone. The hall scales around tall designs. A sky shader shows the same stretch of Vela at every launch site. The floor shader paints the wall shade and darkens the concrete beneath the stand. The vehicle casts its own shadow.

## Reproduce the checks

Use Godot 4.7.2 stable from the project root. The rendered checks need a display. The five captures include a separate aircraft view for comparison.

```sh
python3 tools/check.py --suite hall_daylight --phase-timeout 0 --jobs 1
python3 tools/check.py --suite hall_daylight --rendered --phase-timeout 0 --jobs 1
python3 tools/check.py --suite studios --rendered --phase-timeout 0 --jobs 1
python3 tools/verify.py --suite assembly_day --phase-timeout 0 --jobs 1
python3 tools/check.py --suite sandbox_day --phase-timeout 0 --jobs 1
```
