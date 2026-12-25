extends RefCounted
## A small application port for pages that enter the program shell together.
## Section adapters own their UI and submit commands to their own domain.
signal mount(id: String, panel: Control)
signal navigate(id: String)
signal message(text: String)
signal restore_previous
signal advance(seconds: float)
var views := {}


func page(id: String, view: Control) -> void:
	views[id] = view
	mount.emit(id, view)


func routes() -> Array:
	return []


func prepare(id: String, _fleet: RefCounted) -> String:
	return id


func present(_id: String) -> void:
	pass


func separate_checkpoint() -> bool:
	return not checkpoint_label().is_empty()


func checkpoint_label() -> String:
	return ""


func write(_path: String) -> bool:
	return false


func read(_path: String, _backup: bool) -> String:
	return ""


func caption() -> String:
	return ""
