# Reproduce the paired frames

Use a checkout containing this guide, both commits and Godot 4.7.2 on Linux with Xvfb. Run the block below from the repository root. Each run uses a new temporary directory. The parent gets the merge’s test helper so both use the same input sequence. The game files come from the revision shown.

The parent exits 1 with 15 failed checks. Its first failure is `DESCENT_DAY.descent_repeat.repeated.before_up`. The merge exits 0. Each prints `DONE 79` and writes eight PNGs. Every `VIEW` line gives the trial, point, process frame, seconds, tick, owner, queue status, phase, button caption, approach status and PNG SHA-256. Compare simulation ticks across runs. Process frame counts include loading. On a replay, the driver waits for the restore notice to clear before clicking Arm. On the recorded runs the clock was already visible. The workshop must remain identical through that wait.

```bash
set -euo pipefail
umask 077
here=$PWD
parent=63c0a84bebbc65d0cb2e149141b81e78ad2494af
merge=5df4c3214b85917d532a706c106848726de59422
test "$(git rev-parse "$merge^1")" = "$parent"
for rev in "$parent" "$merge"
do
    work=$(mktemp -d)
    echo "$rev in $work"
    mkdir "$work"/{game,images,home,run}
    git archive "$rev" -- client core fixtures project.godot tests | tar -xf - -C "$work/game"
    helper=tests/sandbox/descent_repeat.gd
    if test "$rev" = "$parent"
    then
        git show "$merge:$helper" > "$work/game/$helper"
    fi
    awk '/^```gdscript$/{src=1; next} /^```$/{src=0} src' \
        "$here/docs/playtests/descent-handoff/replay.md" > "$work/probe.gd"
    (
        cd "$work"
        echo 'f41afd3a18c69a811ea89bfafdea4d268903491453197cd06526a3834aa2184b  probe.gd' | sha256sum -c -
        export HOME="$PWD/home" XDG_RUNTIME_DIR="$PWD/run"
        export XDG_CACHE_HOME="$HOME/cache" XDG_CONFIG_HOME="$HOME/config" XDG_DATA_HOME="$HOME/data"
        export LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=1 OMP_NUM_THREADS=1 MESA_SHADER_CACHE_DISABLE=true
        rc=0
        xvfb-run -a -s '-screen 0 1360x900x24 -nolisten tcp' godot \
            --display-driver x11 --rendering-method gl_compatibility --rendering-driver opengl3_es \
            --audio-driver Dummy --single-threaded-scene --resolution 1280x800 \
            --path "$PWD/game" --log-file "$PWD/godot.log" --script "$PWD/probe.gd" \
            -- "$PWD/images" > output.log 2>&1 || rc=$?
        grep -E '^VIEW |^FIRING |^ARRIVAL |"ok":false|^DONE ' output.log
        grep -qx 'DONE 79' output.log
        test "$(grep -c '^CASE ' output.log)" = 79
        test "$(grep -c '^VIEW ' output.log)" = 8
        if test "$rev" = "$parent"
        then
            test "$rc" = 1
            test "$(grep -c '"ok":false' output.log)" = 15
            grep '"ok":false' output.log | sed -n '1p' | grep -F 'descent_repeat.repeated.before_up'
        else
            test "$rc" = 0
            test "$(grep -c '"ok":false' output.log)" = 0
        fi
        sha256sum images/*.png
    )
done
```

## Capture driver

The driver restores the same workshop twice. Both trials use the original click and key helpers. The second adds an ordinary W-down just before W-up. The script measures the engine and contact windows from the in-game rehearsal.

```gdscript
extends "res://tests/sandbox/descent_repeat.gd"
## Private paired flight, no registry changes. Both restored drafts fly
## through the same Advance s button, including after a failed handoff.
const Ground = preload("res://core/descent/ground.gd")
const EXPECTED := 79
var offer := {}
var fire_step := 0
var stop_step := 0


func _window() -> bool:
	offer = panel.proposal.duplicate(true)
	var valid: bool = not panel.working() and offer.get("ok", false) and nodes.size() == 1 \
		and offer.get("history", []).size() == 1 and offer.has("site") and offer.has("arrival_s")
	check("outcome.proposal", valid, true)
	if not valid:
		return false
	var burn: Dictionary = offer.history.front()
	# First exact eighth after each solver event. No timing from the HUD.
	fire_step = floori((burn.started_s - 9.75) * 8.0) + 1
	stop_step = floori((offer.arrival_s - 9.75) * 8.0) + 1
	var sample := 9.75 + fire_step * 0.125
	valid = burn.id == nodes[0].id and burn.epoch_s == nodes[0].epoch_s and burn.outcome == "Maneuver complete" \
		and 9.75 < burn.started_s and burn.started_s < sample and sample < burn.ended_s and burn.ended_s < offer.arrival_s
	check("outcome.window", valid, true)
	print("FORECAST ", JSON.stringify([burn, sample, offer.arrival_s, offer.impact_mps, offer.remaining_kg, stop_step]))
	return valid


func _steps(first: int, last: int) -> bool:
	for step in range(first, last + 1):
		await click(ROOT + "Advance")
		await _wait()
		var s: Dictionary = line.active().state
		if [line.clock_s, s.tick, s.partial_tick, deck.rate, deck.busy()] != [9.75 + step * 0.125, 1170 + step * 15, 0.0, 0.0, false]:
			print("MISSED ", JSON.stringify([step, line.clock_s, s.tick, s.partial_tick, deck.rate, deck.busy()]))
			return false
	return true


func _at_fire(tag: String) -> void:
	var s: Dictionary = line.active().state
	var queue := line.burns().snapshot()
	check(tag + ".controller", [line.control_owner(), queue.status, queue.run.get("phase"),
		queue.run.get("id"), queue.run.get("tick"), queue.run.get("started_s"),
		queue.run.get("stamp") == Record.stamp(s), queue.nodes == nodes, queue.history.is_empty()],
		["burn", "Firing", "burning", nodes[0].id, s.tick, offer.history[0].started_s, true, true, true])
	check(tag + ".thrust", [s.thrust_n > 0.0, s.fuel_kg < fuel_kg, s.contact_count, s.secured],
		[true, true, 0, false])
	print("FIRING ", JSON.stringify([tag, line.clock_s, s.tick, queue.status, s.thrust_n, s.fuel_kg]))


func _at_surface(tag: String, ship, parts: Array, first_event: int) -> void:
	var s: Dictionary = line.active().state
	var queue := line.burns().snapshot()
	var receipt: Dictionary = queue.history.front() if queue.history.size() == 1 else {}
	var events: Array = line.current().events.slice(first_event)
	check(tag + ".cutoff", [line.control_owner(), queue.status, queue.nodes, queue.run, s.thrust_n],
		["manual", "Maneuver complete", [], {}, 0.0])
	check(tag + ".receipt", [queue.history.size(), receipt.get("id"), receipt.get("outcome"),
		receipt.get("used_kg", 0.0) > 0.0, receipt.get("achieved_mps", 0.0) > 0.0],
		[1, nodes[0].id, "Maneuver complete", true, true])
	check(tag + ".epochs", [receipt.get("epoch_s"), receipt.get("started_s"), receipt.get("ended_s")],
		[nodes[0].epoch_s, offer.history[0].started_s, offer.history[0].ended_s])
	check(tag + ".events", events.map(func(e): return e.kind),
		["Ignition  /  " + nodes[0].id, "Maneuver complete  /  " + nodes[0].id, "Touchdown", "Secured"])
	check(tag + ".body", [line.active() == ship, line.primary_id(), s.name, s.stage, line.pieces().size(),
		s.parts.map(func(p): return [p.id, p.part_id]) == parts], [true, "skein", "Spire", 1, 1, true])
	check(tag + ".secured", [s.contact_count > 0, s.secured, panel.reading.status, panel.reading.track.speed_mps < 1e-6],
		[true, true, "grounded", true])
	# Keep the existing descent flight's physical arrival limits.
	check(tag + ".impact", s.impact_mps > 0.0 and s.impact_mps < 1.0, true)
	check(tag + ".measured", absf(s.impact_mps - offer.impact_mps) < 1e-5, true)
	check(tag + ".propellant", s.fuel_kg < fuel_kg and absf(s.fuel_kg - offer.remaining_kg) < 1e-5, true)
	check(tag + ".epoch", absf(s.anchor.get("tick", -1) / float(s.hz) - offer.arrival_s) < 1e-8, true)
	var miss := Ground.offset(panel.reading.track, offer.site)
	check(tag + ".site", miss.distance_m < 0.01, true)
	print("ARRIVAL ", JSON.stringify([tag, line.clock_s, s.tick, events, receipt, s.contact_count,
		s.secured, s.anchor.get("tick"), s.impact_mps, s.fuel_kg, miss.distance_m]))


func _native(tag: String, point: String) -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var dest := OS.get_cmdline_user_args()[0].path_join(tag + "-" + point + ".png")
	var ok := image.get_size() == Vector2i(1280, 800) and image.save_png(dest) == OK
	var q: Dictionary = line.burns().snapshot()
	check(tag + ".native_" + point, ok and app.session.snapshot() == before, true)
	print("VIEW ", JSON.stringify([tag, point, Engine.get_process_frames(), line.clock_s,
		line.active().state.tick, line.control_owner(), q.status, q.run.get("phase"),
		panel.get_node("Arm").text, panel.reading.status, FileAccess.get_sha256(dest)]))


func _fly_row(tag: String, extra_down: bool) -> Dictionary:
	if not await _load_saved(tag, draft) or not await open_page(tag):
		return {}
	var ship = line.active()
	var parts: Array = ship.state.parts.map(func(p): return [p.id, p.part_id])
	check(tag + ".approach", [ship.state.hz, panel.reading.status, panel.get_node("Anchor").text,
		ship.state.secure_on_contact, ship.state.secured], [120, "approach", "Secure on contact", false, false])
	await click(ROOT + "Anchor")
	check(tag + ".restraint", [ship.state.secure_on_contact, ship.state.secured, line.burns().snapshot() == draft_queue],
		[true, false, true])
	# A restore notice temporarily covers the clock. Keep the same paused
	# approach on fast and slow hosts, including when the notice is gone.
	var at_rest: Dictionary = app.session.snapshot().duplicate(true)
	if not app.nav._clock.is_visible_in_tree():
		await app.nav._clock.visibility_changed
	await process_frame
	if not app.nav._clock.is_visible_in_tree() or at_rest != app.session.snapshot():
		push_error("The paused approach or clock changed during restore")
		return {}
	var armed := await _arm(tag, true)
	await process_frame
	await process_frame
	_protected(tag + ".waiting", armed)
	await _native(tag, "armed")
	var first_event: int = line.current().events.size()
	var frame := Engine.get_process_frames()
	if extra_down:
		key(KEY_W, true)
	_protected(tag + ".before_up", armed)
	key(KEY_W, false)
	_protected(tag + ".released", armed)
	check(tag + ".same_frame", Engine.get_process_frames() == frame, true)
	var states := {"armed": armed, "released": app.session.snapshot()}
	await _native(tag, "released")
	# Both rows edit the same persistent field by visible mouse and key edges.
	await type_digits(ROOT + "Interval", "")
	await press(KEY_END)
	for _i in panel.get_node("Interval").text.length():
		await press(KEY_BACKSPACE)
	await type_digits(ROOT + "Interval", "0.125")
	await press(KEY_ENTER)
	var ready: bool = panel.get_node("Interval").text == "0.125" and app.session.snapshot() == states.released
	check(tag + ".seconds", ready, true)
	if not ready:
		return {}
	var reached := await _steps(1, fire_step)
	check(tag + ".to_fire", reached, true)
	if not reached:
		return {}
	_at_fire(tag)
	states.firing = app.session.snapshot()
	await _native(tag, "firing")
	reached = await _steps(fire_step + 1, stop_step)
	check(tag + ".to_finish", reached, true)
	if not reached:
		return {}
	_at_surface(tag, ship, parts, first_event)
	states.arrived = app.session.snapshot()
	await _native(tag, "arrived")
	return states


func run() -> void:
	check("outcome.boot", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	app = current_scene
	app.slot = "user://descent-outcome-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	await process_frame
	var path: String = app.slot + ".workshop"
	check("outcome.slot", FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"), false)
	if not failed and await _approach():
		draft_queue = line.burns().snapshot()
		if _window():
			var control := await _fly_row("control", false)
			var repeated := await _fly_row("repeated", true)
			for point in ["armed", "released", "firing", "arrived"]:
				check("outcome.same_" + point, control.has(point) and control[point] == repeated.get(point), true)
		check("outcome.intact", Local.read(path) == draft, true)
		check("outcome.cleanup", DirAccess.remove_absolute(ProjectSettings.globalize_path(path)), OK)
	print("DONE ", count)
	quit(1 if failed or count != EXPECTED else 0)
```
