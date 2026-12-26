# Reusing a branch in either assembly bay

**Pending human review.** This proposal covers [YARD-02](../02-yard.md#yard-02--construction-interactions) in the sandbox. It introduces no assembly count, part count, placement quota, automatic staging, required hardware or launch restriction.

## A saved assembly

Select a part to save that part and everything attached below it in the connection tree. The choice follows parent IDs even when parts are mounted sideways or the whole design has rotated. Selecting the vehicle root captures the complete design. Selecting one linked wing captures that wing and its own control surfaces. Its former partner stays on the bench. Linked groups entirely inside the branch retain their edit links.

The [workshop library](../../core/drafting/library.gd) owns saved assemblies separately from filed vehicles. Saving takes a frozen copy without changing the design, selection, undo, redo or filed revision. Each save has a new stable ID, including repeated saves under the same name. An empty name uses the root part's catalogue name. Removing a saved assembly does not remove installed hardware, rewrite a flight or reuse its ID. A prepared placement has its own copy.

| Call on the library | Result |
| --- | --- |
| `assembly_preview(root = 0)` | Detached description of the branch with ID zero, or an empty dictionary for no selection |
| `capture_assembly(name, root = 0)` | Stable ID, or zero and a reason on failure |
| `assembly_index()` | Detached scalar metadata in capture order for labels and search |
| `assemblies()` | Detached descriptions in capture order without the member geometry |
| `assembly(id)` | Detached description including all part transforms, or an empty dictionary for an unavailable ID |
| `remove_assembly(id)` | Whether the entry was removed |
| `propose_assembly(id, parent = 0, port = "bottom", options = {})` | A [placement](../../core/drafting/placement.gd) bound to the current bench revision |
| `attach_assembly(id, parent = 0, port = "bottom", options = {})` | Prepare and apply the entire edit synchronously, returning success and setting the library's reason |

A zero root argument uses the current selection. Index rows include `id`, `name`, original `bay`, `count`, local `root` ID, root `part_id`, disconnected `mate` and `mass_kg`. Loaded mass includes all filled tanks, even when a valve is closed. List and filter using these rows, then open a selected row by its stable ID. A caller can reorder or annotate the returned index without changing the saved assemblies. The existing `assemblies()` descriptions add exposed `ports` and the root subset `mates`. Detailed descriptions also include `parts` in parent-first order.

## Fitting and preview

The [shelf](../../core/drafting/subassemblies.gd) stores each part in root coordinates. For original root basis **B**, root origin **r**, member basis **A** and position **p**, the stored pose is **Bᵀ A**, **Bᵀ(p − r)**. The root becomes the identity pose. Only its former incoming edge and external symmetry link are cut. The source's local part IDs and internal port IDs remain available even if that vehicle is later deleted. A transformed attachment uses the editor's existing [joint calculation](../../core/drafting/joints.gd) once per copy. Child poses are composed with that attachment. Offsets and orientation relative to the former external host are placement choices on the new vehicle.

Socket identity is the pair `(member, id)`. Port descriptions also include `part_id`, local `position` in metres, unit `normal`, radius and kind. The list excludes internal endpoints declared by name. When a mirror or radial turn keeps a seed socket name, a second socket coincident with the actual transformed mate is also occupied. This uses the engine's approximate vector equality in the host frame. The list describes joints only. It cannot certify geometric clearance, fuel routing, or the absence of obstructions.

Choose a receiving part and socket on a nonempty bench. A saved assembly joins by its root to preserve the direction of load, staging and feed paths. Other member ports remain addressable after placement. An omitted or empty `options.mate` prefers the previously disconnected connector. For a whole vehicle, automatic fitting uses the best exposed root connector. If no root connector is exposed, the existing catalogue fitting remains available. An explicit catalogue connector and numeric offsets work as in the part editor, including shared hinge locations. On an empty bench the existing first-part rule places one tree at the origin in the selected bay.

```gdscript
var id := library.capture_assembly("Outer panel", wing_id)
var fit := {"symmetry":"mirror", "mate":"root", "translate_m":Vector3(0, 0.1, 0)}
var work := library.propose_assembly(id, fuselage_id, "starboard", fit)
var ghosts := work.preview_branch(2)
if ghosts.ok:
    while work.prepare_one():
        pass
    if library.bench.apply(work):
        var other_wing_id = work.ids_for(1)[wing_id]
```

For an interactive batch, perform one or more preparation steps per frame. Dropping the proposal cancels remaining work. `preview(n)` provides sampled roots. `preview_branch(n)` includes all descendants of each sampled copy in the flat `placements` array. The `samples` field states how many copies were drawn. The exact requested `repetitions` and full part `count` are available independently of that display sample. Neither preview publishes anything. `ids_for(i)` maps each local member to its installation ID in zero-based copy i. The map is provisional before publication and remains readable after acceptance.

Each installation allocates fresh IDs from the receiving design. Every internal parent and group ID is remapped. Repeated roots are linked to each other. Internal symmetry groups remain independent across copies. Stored stage, fill and enabled settings survive placement, including when a single-part inspector supplies defaults. Stage numbers remain absolute in the receiving design. Review shared ignition and separation events before flight.

The [bench](../../core/drafting/plan.gd) checks the source transaction, revision and complete part count before publication. A stale, foreign, unfinished or numerically unrepresentable proposal leaves the design untouched. The first new root becomes selected. Undo and redo cover all copies in one step. The existing representability checks use Godot array indexing and signed integer IDs, with no silent truncation. Actual memory and running time still grow with installed hardware.

Surface placement takes a point in host metres and a nonzero finite direction. A direction's magnitude has no physical significance. In a single-precision vector the squared length can overflow or underflow while the components are still finite. If ordinary normalization cannot return a unit vector, the joint calculation divides the components by their largest absolute value in scalar precision and normalizes again. Preview, preparation and checkpoint loading share the same finite, right-handed rigid transform test. A degenerate orientation cannot be published and later leave a checkpoint unreadable.

An edit link identifies a group. Its original seed part may have been deleted. Capture preserves the group among the remaining siblings, and placement assigns a fresh link from the first surviving member of each copy. Unlinking or deleting a member of one copy leaves the corresponding group in the other copies intact. A group that spans different parents or part types is invalid under the existing blueprint rules.

## Compatibility and evidence

Until the first shelf save, the library writes the existing `assembly-halls/1` record. After that it writes `assembly-halls/2` with `assemblies.serial` and `assemblies.items`, including when the last entry has been removed. Each item stores an ID, disconnected connector name and a self-contained craft blueprint. No record refers to another assembly. The outer [workshop](../../core/flightline/workshop.gd) and flight formats are unchanged. Restore checks the designated root, disconnected socket, catalogue IDs, geometry, controls, tree, link groups, identities and serials on an isolated candidate before replacing the library. Existing flights continue to own their original blueprints.

Run `python3 tools/check.py --suite subassemblies --phase-timeout 0`. The [flight and construction tests](../../tests/drafting/subassemblies.gd) cover the full catalogue, a powered Swift built from mirrored control surfaces, opposite signed roll responses, a Spire booster release across a saved checkpoint and two separate chemical feeds. The [archive and transaction fixtures](../../tests/drafting/assembly_records.gd) cover malformed loads without losing undo, late numerical failure, stale previews, large serials and a 513-copy ring installed and restored in full. A separate two-billion-member proposal draws three sampled copies without expanding the full ring. No test tries to commit that large proposal.

On a development run with standard Godot 4.7.2, a 1,027-member saved branch with 4,622 available sockets increased the engine's static memory reading by approximately 1.37 MB. The first prototype retained 6.33 MB for that branch. The current shelf stores each frozen member once and refers to immutable catalogue sockets until coordinates are requested. These are local observations, with no performance threshold imposed on players or CI.

### Browsing a mixed shelf

The [index fixture](../../tests/drafting/assembly_index.gd) saves 129 complete Spire and 128 complete Swift designs. Together they contain 3,079 parts and 11,422 exposed sockets. The old listing path built the entire socket projection and erased `ports` and `mates` from each result before filtering. The index copies the eight metadata fields already calculated at capture or restore. Its work scales with the number of entries independent of their part counts.

| Median measurement | Full listing | Metadata index |
| --- | ---: | ---: |
| Query alone | 101.535 ms | 4.736 ms |
| Query and removal of unused fields | 118.456 ms | 4.737 ms |
| Static memory increase while holding query results | 11,274,780 bytes | 243,068 bytes |

These are local headless Godot 4.7.2 measurements for the same library. After two warm-up pairs the probe alternated query order for 17 pairs. Each pair returned identical rows. It sampled `Time.get_ticks_usec()` before and after each query, and `OS.get_static_memory_usage()` before and just after the return, before discarding any geometry. Display rendering, layout, text matching and initial shelf construction are outside this comparison. The timings depend on machine load and serve as observations for review.
