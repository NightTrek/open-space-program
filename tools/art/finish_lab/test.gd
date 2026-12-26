extends SceneTree
## Known sRGB pixels exercise the same measurements as the rendered finishes.
const Meter = preload("res://tools/art/finish_lab/meter.gd")
const Rack = preload("res://tools/art/finish_lab/rack.gd")
var failed := false
var count := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "finish." + id, "ok": ok, "actual": actual, "expected": expected}))


func _initialize() -> void:
	var strip := Image.create_empty(5, 1, false, Image.FORMAT_RGBA8)
	strip.set_pixel(0, 0, Color.WHITE)
	strip.set_pixel(1, 0, Color.BLACK)
	strip.set_pixel(2, 0, Color.RED)
	strip.set_pixel(3, 0, Color("808080"))
	strip.set_pixel(4, 0, Color(1, 1, 1, 0.5))
	var all := Meter.region(strip, Rect2i(0, 0, 5, 1))
	check("opaque", all.pixels, 4)
	check("high_channel", all.high, 2)
	check("black", all.black, 1)
	check("linear", is_equal_approx(all.mean_y, (1.0 + 0.2126 + 0.2158605) / 4.0), true)
	check("empty", Meter.region(strip, Rect2i(4, 0, 1, 1)), {})
	check("outside", Meter.region(strip, Rect2i(-1, 0, 2, 1)), {})
	check("contrast", Meter.contrast(1.0, 0.0), 21.0)
	check("order", Meter.contrast(0.1, 0.7), Meter.contrast(0.7, 0.1))
	check("centre", Meter.patch(strip, Vector2i(1, 0), 0).mean_y, 0.0)
	var palette := [Rack.Shape.WHITE, Rack.Shape.METAL, Rack.Shape.ORANGE, Rack.Shape.GLASS]
	for i in palette.size():
		check("palette." + Rack.COVERS[i].id, Rack.COVERS[i].rgb, palette[i].to_html(false))
	print("DONE ", count)
	quit(1 if failed else 0)
