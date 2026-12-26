# A first flight in Spire

I saved from Assembly during Spire’s powered climb with **00:00:10** on the clock. When I reopened the game and chose **Restore**, I landed on the paused flight deck. The flight number, stage, clock, altitude and speed all matched the readings before I left the deck.

This is one AI-assisted walkthrough of [9f8f1e64](https://github.com/NightTrek/open-space-program/tree/9f8f1e6410b0fd7a1b753a4c8a1bfad2bdb1c771) for [#47](https://github.com/NightTrek/open-space-program/issues/47). I used Godot 4.7.2 stable on Linux with software rendering, a fresh local profile and the ordinary player controls. The images are crops from those sessions. I collected no player study data or performance measurements.

## Find the original rocket

1. Run `godot --path .` from the checkout using a separate test profile. **Vertical bay** opens on **Spire** with seven parts. Select **New rocket**. Check for **New launcher**, zero installed parts and a disabled **Roll out**.
2. Select **Aircraft bay**. I saw **Swift** with 17 parts. Switch back to **Vertical bay**. The blank launcher is still there.
3. Open **Library**. This was my first uncertain choice. I wanted the original Spire, and I saw its name twice. The upper tile says **Spire / Two stages**. The row under **My designs** gives the design number and part count. I chose **01 Spire · 7 parts · Vertical** and checked that seven parts were installed before rollout.

![Design library showing the Spire example above design 01, Swift and the blank launcher](library.jpg)

## Fly and read the map

4. Choose **Roll out**. Check for **01 / Spire**, **PAD** and **Stage 0**. Keep the 150 km target and choose **Guide to orbit**. The clock starts at **1×**. Press **Advance** once. It adds the default interval of 10 seconds to the current time, then pauses the flight. Note your readings. I saw **ASCENT**, **Stage 1**, **00:00:10**, 256.5 m altitude and 52.6 m/s inertial speed. The clock shows only whole seconds, so a slight delay between clicks can change the altitude and speed even when the displayed time matches mine.
5. Choose **Map**. The chart showed a ground crossing in 14.9 seconds. Read the small **Cutoff now** caption before interpreting that line. It predicts what would happen without further thrust or drag. The engine was still at full throttle.

![Vela chart with a cutoff forecast, apoapsis near 404 m and the ground crossing](map.jpg)

## Keep the flight while building

6. Select **Assembly** at the top. Check that the range still shows **1 flight** and the time you noted in step 4. Use **Flight range** to revisit the existing vehicle. **Roll out** starts another flight.
7. For the restart check, use **Save** in the top bar while in Assembly. **Save design** is a separate action in the bay.

![Assembly toolbar with one flight and 00:00:10 on the clock, Save above Save design, and Flight range at left](workshop.jpg)

8. Close the game and run the same command with the same profile. My new session opened in Assembly with zero flights. Choose **Restore**. Before advancing time, check that the paused flight’s number, stage, clock, altitude and inertial speed match your readings from step 4 of this run. This checks one checkpoint during ascent. It does not exercise backup recovery or insertion into orbit.

![Restored Spire on Flight range at stage 1 with 00:00:10 on the clock and Pause selected](restored.jpg)

## One change to try

Label the upper group in the library **Start from an example** and keep **My designs** over the saved rows. Leave the actions unchanged. To test the wording, repeat steps 1–3 and ask a new pilot to reopen design 01 without creating another rocket. Record the first control they choose, then reopen the library and check that the same three design numbers remain. Compare with the current layout before deciding whether to adopt the label.
