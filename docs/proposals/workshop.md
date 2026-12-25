# Assembly in two orientations

**Pending human review.** The current editor offers two ways to work on one underlying blueprint. This proposal records the assumptions used by that implementation. The examples, display settings and catalog size are tunable. Review remains open on how to present the library, mirrored hardware and large builds.

## From a connector to a graph

A part belongs to one rooted tree. Its parent records the physical joint and its local pose is measured in the common craft frame. This representation lets the rigid solver calculate a mass distribution once and detach a connected branch. More complex trusses can later have authored cross-braces on top of the ownership tree. Cycles or missing parents in this tree make a saved design ambiguous and are rejected.

Each joint aligns opposing connector normals using a repeatable reference direction. **Side** selects the starboard socket. **Surface** uses a triangle hit converted to the host frame. The pilot may offset, twist or rotate an installed part. Dimensions and soft warnings support experimentation. There is no automatic ban on uneven connections or intersecting hardware.

For a pair, rotate the attachment by half a turn around the host's nose axis. For a ring of n members, use angles 2πi/n. These are rotations with right-handed frames. The opposite wing keeps its hinge orientation. Linked changes apply to each member in its local frame. Moving a branch keeps descendants' relative poses. Copying produces fresh identifiers and remaps internal links. Without a physical mirror of mesh geometry, a chiral part can look different from its reflection. Review whether separate handed parts would improve control-surface authoring.

The estimate evaluates each enabled firing event at the chosen pressure. Full throttle continues until the first active feed empties. The estimate ignores ascent gravity loss, changing atmosphere and transient response. The live solver includes them. Changing the stage number, fill or enabled flag changes the estimate and later flight.

## Responsive editing

A proposed placement captures a detached branch and its source revision. The camera draws one sample root per available connector label width across the preview. Samples come from the requested angles. A larger pattern presents the full count and offers a cancellable build. The builder spends about half a display interval preparing parts before yielding. This only affects responsiveness.

The two requirements for a single transaction are that the saved parts array can represent the result and that the next serial fits the signed integer used by the engine. A request outside either representation fails before multiplication or allocation. Digits are validated before conversion. There is no smaller gameplay part budget. Large models still cost memory and time, especially when constructing meshes and undo snapshots. A large preview is never a benchmark for a completed vehicle. Possible alternatives include hierarchical instances and incremental scene construction.

Cancel discards the pending work. A different edit, reload or undo invalidates the original proposal. Acceptance produces a single undo step. The workbench, named designs and launched craft are independent records. Recalling or updating a saved design moves it to the most recently used end of the library. Returning from the Program desk reopens the most recently used orientation. An unsaved design is filed before changing halls. Reorienting inside the workshop keeps the current design.

## Verification and reversal

`placement` checks large sampled rings, stale revisions, partial work, ID representation and nested copies. `mount_input` covers real pointer drops, undo, redo, overflow, cancellation and full publication. `blueprints` installs, saves, restores and weighs the entire current catalog. No quota on future content is inferred. Removing the workshop entry points would leave existing campaign saves untouched. Keep the versioned blueprint reader for previously filed designs.
