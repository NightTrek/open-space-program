# Inspecting reusable assemblies in the workshop

**Pending human review.** This [YARD-02](../02-yard.md#yard-02--construction-interactions) proposal covers the shelf and the handoff to placement in the sandbox. Page sizes follow the available space. This view introduces no library, member, name length, search, fit or launch limits.

## Player workflow

1. Select the base of a branch in either bay and open **Library → Assemblies**. The first preview shows that part and everything connected through it. Selecting the vehicle root includes the whole design. The shelf follows the [saved branch rules](subassemblies.md) for fuel, links, staging, placement and storage.
2. Enter a name, then press Enter or **Save branch**. An empty name uses the root part’s catalogue name. Every save creates an independent entry. The number beside each name distinguishes repeated names. Saving to the collection leaves the design and its undo history alone. Save the workshop to retain the collection on disk.
3. Search the collection with Ctrl+F or Command+F. The view looks for all the words in any order across the name, number, original bay and root part name or catalogue ID. Matching ignores case. The newest capture appears first. **Current branch** clears the search and returns to the editable name.
4. Choose **Parts** to inspect a member, its parent and mount, stage or disabled state and loaded mass. Choose **Open ports** to identify a free socket on a numbered member. The marker follows its physical anchor as the camera moves or the assembly separates. XYZ coordinates in metres stay in the saved root’s local frame. The marker also shows sockets on the far side of a part. Rotate the model to inspect the approach.
5. Check the proposed host and saved root mate. **Place in bay** passes the saved ID to the workshop. An empty design takes the assembly as its root. With an existing design the receiving port and final mate are placement choices. Selecting a port on the shelf only identifies it in the model. A free connector alone does not establish a safe fit or a clear fuel path. Inspect the placement and staging before accepting the edit.
6. **Remove…** shows the entry’s name and ID. **Keep assembly** has initial focus. Escape cancels the review. Deleting the entry leaves installed copies and flights alone.

## Input and integration

Up, Down, Page Up and Page Down browse while the search field retains focus. Enter moves focus to the result. Home and End on a row select the first and last item. A wheel over a list or the previous and next buttons moves by one page. Tab and Shift+Tab traverse the active controls. During removal they stay within the two review actions. Escape returns to the bay when no review is open.

Drag on the model to rotate, use the wheel to zoom, or use middle or right drag to pan. Click hardware to select its entry. **Focus** centres the active part. **Fit** restores the whole assembly. **Explode** uses the workshop’s display separation and leaves the stored geometry unchanged.

The [shelf](../../client/drafting/assembly_shelf.gd) is a child of the workshop in the existing 1280 × 720 content area. The host positions it below navigation and gates the underlying editor’s input while it is visible.

| Interface | Responsibility |
| --- | --- |
| `present(library, preferred = 0)` | Load a detached selection and collection. A saved ID reopens that entry. With no selection the first available entry is shown. |
| `changed()` | One successful capture or removal. The workshop owns persistence. |
| `placement_requested(id)` | Emitted once after the shelf closes. The inspector owns the placement proposal, preview, mate selection, commit and undo. |
| `hidden` | Restore the workshop’s controls on close. |

The shelf rechecks the branch before capture and the archived entry before placement or removal. A changed host requires a fresh look at the current selection. If the record disappears during review, the shelf refreshes the collection without acting on another ID.

## Evidence

Run `python3 tools/check.py --suite assembly_shelf --phase-timeout 0` and repeat with `--rendered` on a display. The [focused suite](../../tests/drafting/assembly_shelf.gd) sends pointer, wheel and keyboard input to the real shelf and workshop library. It visits both bays, searches more than 250 entries, covers repeated and long names, verifies a detached selection and checks stale edits and dismissal. The hardware tests compare the rendered branch and aircraft against their empty hangars at the projected root. Other checks sample the exploded socket marker and removal button in the final frame. The four images are local test artifacts. Host integration, durable restoration and flying an attached branch belong to the separate workshop journeys.
