# Flight centre

Press **F1** to open Flight centre. It pauses the shared clock so you can browse designs and choose a vehicle. With a mouse, use the button for your current view:

- **Assembly:** click the arrow just right of **Roll out**.
- **Compact flight or map:** click **Centre F1** near the top right.
- **Detailed flight panel (F3):** click **Flight centre** at the top left.

Press **F1**, **Escape**, **Back** or the controller's **B** button to return. A flight stays paused until you restart the clock.

If you opened the centre from the Library or the launch point editor, **Back** resumes that dialog with the draft intact. Choosing a bay starts a fresh view of the selected design. Apply launch point edits before choosing a bay.

![The Flight centre header shows Save all, Restore and Load backup above an empty design and a paused flight](playtests/assembly-floor/first-build-centre.png)

In this example, **First build** is still in flight even though the vertical bay is empty. Choose **Resume flight** to fly it again. Choose **Restore** only if you want to replace the live session with a saved one.

## From a first launch to two active flights

1. The game opens in the **Vertical bay**. Rename Spire and try a search in the catalog. Press **F1** and check the rocket preview. **Back** keeps the search and your edits. Opening the centre alone does not file the design.
2. Select **Roll out** and, with the default target, **Guide to 150 km**. After separation, press **F1** again. The **Live fleet** shows separate rows for the primary and the released stage. The altitude, flight phase and mission time belong to each vehicle. The top strip shows the shared clock.
3. Pick **Stage 1**. Check the stage mass, remaining propellant and Oriel's reading. You are previewing it. **Back** returns to the upper stage. **Resume flight** switches the flight deck to the selection, still paused. A separated stage retains its own controls and limitations.
4. Return to the centre and choose **Aircraft bay**. The design shown there is the one you will open. Switching bays keeps an edited rocket in the library. You can **Roll out** Swift without ending the rocket flight.
5. Press **F1** and select the stage again. Choose **Open bearing** to inspect that stage with [Oriel](survey-pilot.md). Return to the centre to resume the primary. Try **M** for the trajectory and **Flights** for the full flight tools.

In this [earlier fleet example](assets/centre_roster.png), the primary is at about 150 km and its first stage is coasting at 86.9 km. Swift has just rolled out. The compass reading belongs to the stage. Its own launch point is about 632 km away along the surface, due west. Choosing the stage in the list does not steer it or spend propellant. Practice vehicles created in orbit can lack a ground launch. Use Oriel's **Mark** in that case.

## Choose a vehicle or load a checkpoint

| Action | Result |
| --- | --- |
| **Back** | Return to the previous bay or flight. A flight stays paused. |
| **Resume flight** | Select this live vehicle. No checkpoint is opened. |
| **Open bearing** | Select this live vehicle and open Oriel's instrument. |
| **Save all** | Store both bays and all flights. A preview in the list does not change the active vehicle in the save. |
| **Restore** | Replace the live session with the latest save. If it won't load, try **Load backup**. |
| **Load backup** | Open the previous valid checkpoint. Choose **Restore** before saving again to return to the latest one. |

### Protect your workshop when switching versions

Close the game before starting an older version. Copy `program.json.workshop` and, if present, `program.json.workshop.bak` to a separate folder. Look in the [default Godot user data folder](https://docs.godotengine.org/en/stable/tutorials/io/data_paths.html):

- **Windows:** `%APPDATA%\Godot\app_userdata\Open Orbit • First Freight`
- **macOS:** `~/Library/Application Support/Godot/app_userdata/Open Orbit • First Freight`
- **Linux:** `~/.local/share/godot/app_userdata/Open Orbit • First Freight` (if you set `XDG_DATA_HOME`, use that instead of `~/.local/share`)

If **Restore** fails in the older version or you’re unsure what loaded, **quit without saving**, even if **Load backup** succeeds. One save, including **Ctrl+S** or **Command+S**, can replace the newer checkpoint.

Reopen the version that created the checkpoint and choose **Restore**. Look for **Workshop restored**. If you had flights, press **F1** and check the vehicle names and worlds in **Live fleet**. The flight count and clock can match a different fleet. If anything looks wrong, quit without saving.

The Library's **Load prior save** uses the same backup as **Load backup**. A successful load replaces both bays and all flights. **Save a new copy** duplicates only the current design and makes the copy active. It doesn't save the workshop.

### Retry a launch

On the pad, press **F1**, choose **Save all** and check for **Workshop saved**. Press **F1** to return to the pad. After your launch, open Flight centre again.

- To discard the attempt, choose **Restore** without saving again. This rolls back both bays and every flight.
- To keep the attempt too, choose **Save all** once. When **Workshop saved** appears, choose **Load backup** for the pad. **Restore** still opens the attempt until you save again.

**Saving the attempt twice can replace the pad checkpoint**, even while paused. The backup can hold the same flight as the latest save.

## Controls

Use **Tab** and **Shift+Tab** to move between controls, then **Enter** or **Space** to activate the focused button. The directional pad and **A** select controls on a gamepad. Scroll the fleet with the wheel or move focus through the rows. The selected vehicle's full name appears on the action buttons for assistive technology. Avoid assuming that a highlighted row is already under control.

When you leave the deck, held commands are released and a temporary bearing watch ends. A saved flight can reuse numbers from an older fleet. If the fleet changes while an action is pending, the game asks for a fresh selection. A failed restore leaves the live workshop available.

[Build a first rocket](13-engineering.md) · [Fly an aircraft circuit](23-aircraft.md) · [How selection is verified](proposals/flight-centre.md)
