extends RefCounted
## Render at the window's pixel density. The inverse container scale keeps
## canvas positions, camera projections and picking rays in the same units.


static func pixels(host: Control, logical: Vector2) -> Vector2i:
	var world := host.get_viewport().get_screen_transform() * host.get_global_transform_with_canvas()
	var density := world.get_scale().abs().max(Vector2.ONE)
	return Vector2i((logical * density).ceil())


static func fit(host: Control, logical: Vector2, screen: SubViewportContainer, scene: SubViewport) -> void:
	var physical := pixels(host, logical)
	scene.size_2d_override = Vector2i(logical)
	scene.size_2d_override_stretch = true
	scene.size = physical
	screen.size = physical
	screen.scale = logical / Vector2(physical)
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
