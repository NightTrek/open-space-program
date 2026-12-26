# Flight centre

Click **Flight centre** at the top left or press **F1**. The centre pauses flight, shows the designs you can open and lets you choose a vehicle on the shared clock. Press **F1**, **Escape**, **Back** or the controller's **B** button to return. You can reopen a running flight and decide when to restart the clock.

If you opened the centre from the Library or the launch point editor, **Back** resumes that dialog with the draft intact. Choosing a bay starts a fresh view of the selected design. Apply launch point edits before choosing a bay.

![Oriel beside Spire and Swift in the two assembly bays](assets/centre_first.png)

## From a first launch to two active flights

1. The game opens in the **Vertical bay**. Rename Spire and try a search in the catalog. Press **F1** and check the rocket preview. **Back** keeps the search and your edits. Opening the centre alone does not file the design.
2. Select **Roll out** and **Guide to orbit**. After separation, press **F1** again. The **Live fleet** shows separate rows for the primary and the released stage. The altitude, flight phase and mission time belong to each vehicle. The top strip shows the shared clock.
3. Pick **Stage 1**. Check the stage mass, remaining propellant and Oriel's reading. You are previewing it. **Back** returns to the upper stage. **Resume flight** switches the flight deck to the selection, still paused. A separated stage retains its own controls and limitations.
4. Return to the centre and choose **Aircraft bay**. The design shown there is the one you will open. Switching bays keeps an edited rocket in the library. You can **Roll out** Swift without ending the rocket flight.
5. Press **F1** and select the stage again. Choose **Open bearing** to inspect that stage with [Oriel](survey-pilot.md). Return to the centre to resume the primary. Try **M** for the trajectory and **Flights** for the full flight tools.

![Caldera in orbit, its selected coasting stage and Swift on the runway](assets/centre_roster.png)

Here the primary is at about 150 km and its first stage is coasting at 86.9 km. Swift has just rolled out. The compass reading belongs to the stage. Its own launch point is about 632 km away along the surface, due west. Choosing the stage in the list does not steer it or spend propellant. Practice vehicles created in orbit can lack a ground launch. Use Oriel's **Mark** in that case.

## Choose a vehicle or load a checkpoint

| Action | Result |
| --- | --- |
| **Back** | Return to the previous bay or flight. A flight stays paused. |
| **Resume flight** | Select this live vehicle. No checkpoint is opened. |
| **Open bearing** | Select this live vehicle and open Oriel's instrument. |
| **Save** | Store the current workshop and flights. A preview in the list does not change the active vehicle in the save. |
| **Restore** | Replace the live session with the last valid saved workshop. Save any changes you want to keep first. |
| **Load backup** | Open the previous valid checkpoint. The primary file stays on disk. |

Use **Tab** and **Shift+Tab** to move between controls, then **Enter** or **Space** to activate the focused button. The directional pad and **A** select controls on a gamepad. Scroll the fleet with the wheel or move focus through the rows. The selected vehicle's full name appears on the action buttons for assistive technology. Avoid assuming that a highlighted row is already under control.

When you leave the deck, held commands are released and a temporary bearing watch ends. A saved flight can reuse numbers from an older fleet. If the fleet changes while an action is pending, the game asks for a fresh selection. A failed restore leaves the live workshop available.

[Build a first rocket](13-engineering.md) · [Fly an aircraft circuit](23-aircraft.md) · [How selection is verified](proposals/flight-centre.md)
