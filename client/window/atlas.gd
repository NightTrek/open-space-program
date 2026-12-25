extends RefCounted
## Deterministic texture sources shared by the stars and all four bodies.

static func noise() -> Texture2D:
	var source := FastNoiseLite.new()
	source.seed = 368
	source.frequency = 0.012
	source.fractal_octaves = 7
	source.fractal_gain = 0.54
	var image := source.get_seamless_image(768, 768)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func impacts() -> Texture2D:
	var random := RandomNumberGenerator.new()
	random.seed = 93243
	var side := 1024
	var image := Image.create_empty(side, side, false, Image.FORMAT_R8)
	image.fill(Color(0.5, 0, 0))
	for i in 1680:
		var x := random.randi_range(0, side - 1)
		var y := random.randi_range(0, side - 1)
		var r := 1.75 + 38.0 * pow(random.randf(), 13.0)
		var box := ceili(r * 1.24)
		for j in range(-box, box + 1):
			for k in range(-box, box + 1):
				var t := sqrt(j * j + k * k) / r
				if t > 1.24:
					continue
				var rim := 0.27 * exp(-pow((t - 0.93) * 9.0, 2.0))
				var hollow := 0.276 * (1.0 - smoothstep(0.48, 0.91, t))
				var peak := 0.123 * (1.0 - smoothstep(0.02, 0.27, t))
				var u := posmod(x + k, side)
				var v := posmod(y + j, side)
				var z := image.get_pixel(u, v).r
				var value := lerpf(z, 0.5 + rim - hollow + peak, 1.0 - smoothstep(0.88, 1.24, t))
				image.set_pixel(u, v, Color(value, 0, 0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
