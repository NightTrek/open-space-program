extends RefCounted
## Measure the stored sRGB pixels, omitting background and partially covered edges.


static func region(image: Image, box: Rect2i) -> Dictionary:
	if not Rect2i(Vector2i.ZERO, image.get_size()).encloses(box):
		return {}
	var pixels := 0
	var high := 0
	var black := 0
	var total := 0.0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var c := image.get_pixel(x, y)
			if c.a8 != 255:
				continue
			pixels += 1
			high += int(c.r8 == 255 or c.g8 == 255 or c.b8 == 255)
			black += int(c.r8 == 0 and c.g8 == 0 and c.b8 == 0)
			total += c.srgb_to_linear().get_luminance()
	if not pixels:
		return {}
	return {"pixels": pixels, "high": high, "black": black, "mean_y": total / pixels}


static func contrast(a: float, b: float) -> float:
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


static func patch(image: Image, centre: Vector2i, radius: int) -> Dictionary:
	var offset := Vector2i(radius, radius)
	return region(image, Rect2i(centre - offset, 2 * offset + Vector2i.ONE))
