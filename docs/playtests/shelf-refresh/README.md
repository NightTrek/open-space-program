# Workshop parts · M50-34

Start with Spire in the vertical bay on a fresh profile. Leave the parts
in preview so you can compare the design before and after browsing.

1. Select **Tanks**, type `tank` and go to the second page (7–12 of 93).
   **Clear** below the list should restore **All categories**, **All fuels**
   and parts 1–6 of 504. Repeat after choosing Flask. Activate Clear from
   the keyboard. Focus should return to Flask with its preview intact.
   Escape should dismiss the preview and leave focus on Flask.
2. Select Drum, type `tank` and clear the filters. Pin Drum, turn on the
   star filter and unpin it. The filtered list empties. **Browse all parts**
   should show Drum selected without a star. Press Escape.
3. Choose Kerolox under **All fuels** and type `zzzz`. Click the clear icon
   inside the search field. The 51 Kerolox results should return. **Clear**
   below the list restores all fuels.
4. Select **Tanks** and choose Drum. Open **Specs** then **Compatible motors**.
   Search should have focus and read `motor`. Expect **All categories**
   and **Kerolox**, with the previous preview gone. In **Engine sets**
   choose the Cinderleaf rating under **1.60 m**. The ethanol tank, oxygen
   tank and motor should replace the previous results.

## Reproduce the checks

```sh
python3 tools/check.py --suite shelf_refresh --phase-timeout 0
python3 tools/check.py --suite workshop_layout --phase-timeout 0
python3 tools/check.py --suite site_ui --phase-timeout 0
```

The shelf test counts actual filter calls and compares the normal button
styles by instance ID. It also checks the same Wren preview at atmospheric
and airless test sites, including the updated thrust, tooltip and accessible name.

| Action | On `e2527b9` | With this change |
|---|---|---|
| Clear on page two of Tanks with `tank` typed | Two scans, 93 then 504 results | One scan, 504 results |
| Results at the native search notification | 93 | 504 |
| Unchanged row styles retained on selecting Drum | 0 of 5 | 5 of 5 |
| Styles retained while typing t, ta, tan, tank | 0, 0, 0, 0 | 6, 4, 6, 6 |

These are counts of repeated work. Frame times depend on the machine and display.
