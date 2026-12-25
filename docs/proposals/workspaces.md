# Built-in program sections

**Pending human review.** This is an application integration option for concurrent contributors. The current program, game authority and save formats remain available. No review threshold, ownership lock or branch policy is proposed.

## Add a screen without a central script list

1. Put the feature's domain logic in its own directory. Keep the primary command implementation independent of controls, shaders, timers and files.
2. Implement a presentation adapter extending `client/workspaces/section.gd` under `client/modules/`. See [the engineering adapter](../../client/modules/engineering.gd). Declare its entry routes and return the page to display from `prepare`. Mount a control through `page` on first use and call its presentation function from `present`. A menu button or existing workflow can navigate to the route.
3. On a shared campaign screen, use the fleet passed into the current call. A restore can replace nested objects, so do not retain an old reference after activation. Emit `advance` when a user requests elapsed campaign time. Keep decisions and accounting in the domain.
4. To store an independent session, return a nonempty label from `checkpoint_label`, implement `write` and `read` with a distinct path, and provide a clock caption. The host checks a restored destination before display. The adapter decides what data constitutes a valid complete session. The shared file adapter rotates a previous checkpoint only after validating both the new data and the previous record.
5. Declare an independent journey in `tests/suites/`. Add the owned paths and integration vocabulary to the [context map](../12-domains.md). The optional queries help other contributors plan changes.

## Runtime decisions to review

The workspace registry uses Godot's packaged resource listing in deterministic path order. Only scripts shipped in the built-in module directory are discovered. An installed module is trusted game code. Neither a saved path nor a PR description chooses a script. No downloaded plugin execution or mod sandbox is provided.

Godot uses the route as a node name, so it must be representable as one. Existing built-in routes and pending names are checked before a section registers. Reusing the same name for two destinations would leave clicks and save routing ambiguous. A conflict rejects that registration as a unit and explains the collision without changing the prior route. A future alternative could use explicit namespaced URIs and keep node names local. Legacy screens that create panels lazily are listed at discovery so they remain reachable.

This first adapter owns both assembly halls and the range. On the Program page, Save and Restore act on the fleet. On either workshop page, the independent file adds `.workshop` to the program slot. Its prior valid checkpoint uses `.bak`. The tutorial retains its own freight slot. Reverting the discovery hook would remove those menu entries without modifying the fleet checkpoint.

`workspaces` exercises overlapping routes, invalid node names, lazy construction, a shared section and independent saves. `hangar_day` repeats real navigation after five fresh starts. The shipping self-test exercises discovery inside an exported package.
