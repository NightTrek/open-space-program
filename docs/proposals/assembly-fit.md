# Fitting saved branches in the workshop

**Pending human review.** This [YARD-02](../02-yard.md#yard-02--construction-interactions) change connects the [assembly shelf](assembly-shelf.md) to the existing workshop inspector, preview camera and construction transaction. It adds no limit on copies, member count, connector reuse, fuel, stage, cost or launch.

## Position and inspect

1. Choose **Place in bay** on a saved assembly. The shelf hands its stable ID to the inspector. The design, installed mass, flight estimates and undo stack stay unchanged during preview.
2. Select a host from the installed list, its arrows or the 3D view. The first selector names a port on that host. The second selects a connector on the saved root. A disconnected branch defaults to its saved mate. A whole design uses automatic matching. Choose a catalogue connector to override that default. The current pair is shown in host-to-root order.
3. **Parent** marks a connector already tied to the host’s parent. **In use** identifies an occupied endpoint. Shared mounts remain available. Port status describes connections and cannot establish geometric clearance. **Surface** uses a fresh point and normal from the scene. Moving to a different host through the list asks for a new pick on that host.
4. Choose a single copy, mirror or radial pattern. Gap is in metres and twist is in degrees. The **Stages** menu beside twist lists the saved motor and release events per copy, including disabled hardware. The placement preserves the original event numbers, fill fractions and enabled flags. Check coincident events against the existing vehicle before flight.
5. The inspector reports the entire addition’s loaded mass and catalogue materials estimate in credits. The estimate follows the same per-part prices as flight estimates. No credits are spent. On an empty bench the existing first-placement rule puts one complete tree at the origin. No receiving port or symmetry choice is needed for that first tree.
6. Select **Attach** or **Start with** to commit. A large job opens the existing pattern review before any installation. **Build full pattern** prepares every member. Cancellation abandons the staged work. A completed installation, including all copies, is one undoable edit. **Cancel** in the inspector, switching to another editor tab or choosing catalogue hardware leaves placement mode.

## Rendering and confirmation

The [fit adapter](../../client/drafting/assembly_fit.gd) reads the library’s detached entry and the selected host. The [inspector](../../client/drafting/inspector.gd) requests a [domain proposal](subassemblies.md) and previews every member of each visible copy, including internal link groups and gear. The existing connector-label spacing and the number of members in each copy determine how many angles to show. Larger rings spread those samples around the full circle. The inspector reports sampled and requested copies separately. The [batch review](../../client/drafting/batch.gd) reports displayed and requested part counts. Neither number changes how many members get installed.

The [studio rig](../../client/studios/rig.gd) keeps ghosts outside the installed picking map. In exploded view the full preview branch follows the installed host’s displacement. At normal spacing, gear brackets use their proposed parent’s geometry. Camera fitting includes every displayed member.

Only the latest submitted proposal can finish. At confirmation the inspector checks the library’s current bench, host selection, saved record and fit inputs. The bench then checks ownership, edit revision and completion at publication. A removed entry, changed host, cancelled session or superseded batch cannot place the prior branch. A successful handoff clears its temporary fields and returns to the ordinary editor.

## Host contract and evidence

The workshop calls `inspector.set_assembly(library, id)` and keeps the ordinary attachment, connector and surface callbacks. While active, `inspector.assembly_id` identifies the entry. `inspector.cancel_assembly()` clears the preview. Passing `false` defers refresh to an immediately following rebuild. Forward the displayed count with `batch.present(work, inspector.candidate.placements.size())` and return the prepared proposal to `inspector.accept(work)`.

Run `python3 tools/check.py --suite assembly_fit --phase-timeout 0` and repeat with `--rendered` on a display. The [fixture](../../tests/drafting/assembly_fit.gd) uses the real editor, menus, mesh transforms, input events and bench. It compares previews and installations for a mirrored pair and both sampled and complete patterns. A two-billion-part proposal is cancelled at review. A smaller sampled ring is installed in full and undone. A Swift placed on an empty bench exercises the aircraft orientation and its three gear brackets. Additional cases cover changed hosts, stale jobs, mixed stages, partial fill, disabled engines and ordinary editor restoration. Related focused suites are `assembly_shelf`, `subassemblies`, `mount_input`, `drafting_ui` and `studios`.

## Integration and review evidence

Open **Library → Assemblies** in either bay. The library and batch windows trap Tab and directional focus within their visible controls. Closing the library returns focus to its button. The parts catalogue receives wheel events only when it is actually under the pointer. The [guard journey](../../tests/drafting/assembly_guards.gd) overlaps both scrolling lists. It also checks that the Roll out button behind the library stays unreachable. The [sandbox journey](../../tests/drafting/assembly_day.gd) repeats the original four-Tab sequence in a fresh game.

A surface hit is local to the selected host. Choosing **On surface** again after a socket change clears the old hit and requests a new one. The guard installs the branch on a different part, then reconstructs the mating point and normal from the placed transforms. Malformed blueprint schema types also have regression cases in [assembly records](../../tests/drafting/assembly_records.gd). A failed restore leaves the design and undo history intact.

The suggested angular sample count divides the available label slots by the number of members per branch, rounded up to show at least one whole copy. The final physical build remains independent of preview density. A retry reserves a fresh domain proposal and keeps the existing preview meshes. Other approaches include drawing a coarse combined mesh for each omitted copy, or letting the player choose the display detail.

To reproduce the scale probe, capture Spire's lower stage. Attach it 513 times radially to a pod and save the complete 1,027-member assembly. Begin a new pod, preview 100 copies, open the pattern review and cancel. Record mesh counts at the end of preview and the change in static memory from the single-copy state. Two local headless runs per revision with Godot 4.7.2 gave the following observations. CPU times cover the editor thread while computing and displaying the proposed pattern, excluding the initial load and any actual build.

| Reading | Earlier preview | Whole copies by member count |
| --- | ---: | ---: |
| Preview meshes | 22,594 | 1,027 |
| Additional static memory | 127.85 MB | about 1 KB |
| Update CPU time | 977–1,916 ms | 72–88 ms |
| Open review CPU time | 466–663 ms | 50–73 ms |
| Members requested | 102,700 | 102,700 |

These runs used a shared Linux host under varying load. The counter measures Godot's static allocation delta. It excludes GPU memory and a first complete copy that both variants already held. The large pattern stopped at review. The smaller 46-member pattern test checks every installed member, linked groups and undo. No measured time serves as a build requirement.
