extends RefCounted
## Place labels clear of the north arrow, ruler, site symbols and other
## labels. At touchdown every symbol can legitimately share one pixel.
const BOX := Vector2(62, 24)
const START := {"Coast": 5, "Burns": 3, "Site": 7}


static func arrange(size: Vector2, marks: Array) -> void:
	var centre := size * 0.5
	var occupied := [Rect2(centre-Vector2(35, 35), Vector2(70, 70)), Rect2(0, 0, 84, 84),
		Rect2(0, size.y-58, 158, 58)]
	for mark in marks:
		occupied.append(Rect2(mark.point - Vector2(17, 17), Vector2(34, 34)))
	var bounds := Rect2(Vector2.ZERO, size).grow(-3.0)
	for mark in marks:
		mark.box = _place(mark, bounds, occupied)
		occupied.append(mark.box)


static func _place(mark: Dictionary, bounds: Rect2, reserved: Array) -> Rect2:
	var preferred: int = START[mark.name]
	var spacing := BOX.y+4
	var distance := spacing*2.0
	while distance < bounds.size.length():
		for i in [0, 1, -1, 2, -2, 3, -3, 4]:
			var ray := Vector2.RIGHT.rotated((preferred+i)*PI*0.25)
			var box := Rect2(mark.point + ray*distance - BOX*0.5, BOX)
			if not bounds.encloses(box):
				continue
			if not reserved.any(func(other): return other.intersects(box)):
				return box
		distance += spacing
	return Rect2()
