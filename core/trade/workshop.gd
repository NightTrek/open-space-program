extends "res://core/trade/market.gd"
## One FIFO workshop per sample port. Work is measured in integer joules.
## Jump between completions and deadlines, independent of render frequency.


func _produce(id: String, port: String, recipe_id: String, batches: int) -> String:
	if not state.ports.has(port) or not _initial.recipes.has(recipe_id) or batches <= 0:
		return "recipe"
	var recipe: Dictionary = _initial.recipes[recipe_id]
	var store: Dictionary = state.ports[port]
	for cargo in _sorted(recipe.input_g):
		if recipe.input_g[cargo] > available_g(port, cargo, CARRIER) / batches:
			return "stock"
	for cargo in _sorted(recipe.output_g):
		if recipe.output_g[cargo] > room_g(port, cargo) / batches:
			return "capacity"
	for cargo in _sorted(recipe.input_g):
		var query := {"port": port, "cargo_id": cargo, "reservation": "", "owner": CARRIER}
		_move(query, recipe.input_g[cargo] * batches, {"reservation": id})
	for cargo in _sorted(recipe.output_g):
		var reserved: int = store.reserved_space_g.get(cargo, 0)
		store.reserved_space_g[cargo] = reserved + recipe.output_g[cargo] * batches
	store.queue.append(id)
	state.jobs[id] = {"id": id, "port": port, "recipe": recipe_id, "remaining": batches,
		"completed": 0, "progress_j": 0, "batch_j": recipe.duration_s * recipe.power_w,
		"power_w": recipe.power_w, "status": "queued"}
	_update_queue(store)
	return ""


func _update_queue(store: Dictionary) -> void:
	if not store.queue.is_empty():
		var job: Dictionary = state.jobs[store.queue[0]]
		job.status = "running" if store.energy_j > 0 else "unpowered"


func _cancel_job(id: String) -> String:
	var job: Dictionary = state.jobs[id]
	if job.status in ["complete", "cancelled"]:
		return "closed"
	var recipe: Dictionary = _initial.recipes[job.recipe]
	var store: Dictionary = state.ports[job.port]
	# Committed batches keep their outputs. Unfinished feed returns to stock
	# while energy already consumed stays spent.
	var query := {"reservation": id}
	_move(query, _grams(query), {"reservation": ""})
	for cargo in recipe.output_g:
		store.reserved_space_g[cargo] -= recipe.output_g[cargo] * job.remaining
	job.status = "cancelled"
	store.queue.erase(id)
	_update_queue(store)
	return ""


func _charge(port: String, joules: int) -> String:
	if not state.ports.has(port) or joules <= 0:
		return "energy"
	if joules > INT_MAX - state.ports[port].energy_j:
		return "overflow"
	state.ports[port].energy_j += joules
	_update_queue(state.ports[port])
	return ""


func _complete_batch(job: Dictionary) -> void:
	var recipe: Dictionary = _initial.recipes[job.recipe]
	var store: Dictionary = state.ports[job.port]
	for cargo in _sorted(recipe.input_g):
		_move({"reservation": job.id, "cargo_id": cargo}, recipe.input_g[cargo], {}, true)
	for cargo in _sorted(recipe.output_g):
		var grams: int = recipe.output_g[cargo]
		store.reserved_space_g[cargo] -= grams
		_issue(cargo, grams, job.port, "", "batch/" + job.id)
	job.remaining -= 1
	job.completed += 1
	job.progress_j = 0
	if job.remaining == 0:
		job.status = "complete"
		store.queue.pop_front()
	state.events.append({"kind": "batch", "id": job.id, "batch": job.completed, "time_s": state.clock_s})
	state.revision += 1


func advance_to(epoch_s: int) -> bool:
	if epoch_s < state.clock_s:
		return false
	var ports: Array = state.ports.keys()
	ports.sort()
	while state.clock_s < epoch_s:
		var step_s: int = epoch_s - state.clock_s
		var expirations := {}
		for book in [state.orders, state.contracts]:
			for item in book.values():
				# A delivery at the negotiated deadline still qualifies.
				if item.status == "open" and item.deadline_s >= 0 and item.deadline_s < epoch_s:
					step_s = mini(step_s, item.deadline_s + 1 - state.clock_s)
					expirations[item.id] = item
		var active := []
		for port in ports:
			var store: Dictionary = state.ports[port]
			if store.queue.is_empty() or store.energy_j == 0:
				continue
			var job: Dictionary = state.jobs[store.queue[0]]
			var remaining_j := mini(job.batch_j - job.progress_j, store.energy_j)
			var seconds: int = 1 + (remaining_j - 1) / job.power_w
			step_s = mini(step_s, seconds)
			active.append(job)
		state.clock_s += step_s
		for job in active:
			var store: Dictionary = state.ports[job.port]
			var used := mini(store.energy_j, mini(job.batch_j - job.progress_j, step_s * job.power_w))
			store.energy_j -= used
			job.progress_j += used
			if job.progress_j == job.batch_j:
				_complete_batch(job)
			_update_queue(store)
		var ids := expirations.keys()
		ids.sort()
		for id in ids:
			var item: Dictionary = expirations[id]
			if item.deadline_s < state.clock_s:
				state.events.append({"kind": "expiry", "id": id, "time_s": state.clock_s,
					"refund_mcr": item.escrow_mcr})
				_close(item, "expired")
				state.revision += 1
	return true
