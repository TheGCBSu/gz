extends RefCounted
## Small icons drawn in code (no image files needed).


static func bullet() -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var w := Color(1, 1, 1, 0.55)
	img.fill_rect(Rect2i(11, 14, 10, 14), w)            # casing
	img.fill_rect(Rect2i(9, 27, 14, 3), w)              # rim
	for i in 9:                                          # pointed tip
		var half := 5 - int(i * 0.55)
		img.fill_rect(Rect2i(16 - half, 14 - i, half * 2, 1), w)
	img.fill_rect(Rect2i(11, 17, 10, 1), Color(1, 1, 1, 0.0))   # seam between tip and casing
	return ImageTexture.create_from_image(img)


static func moon() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := Vector2(x + 0.5, y + 0.5)
			if p.distance_to(Vector2(30, 32)) < 22.0 and p.distance_to(Vector2(40, 26)) >= 18.0:
				img.set_pixel(x, y, Color(0.95, 0.9, 0.6))
	return ImageTexture.create_from_image(img)


static func sun() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x + 0.5, y + 0.5) - Vector2(32, 32)
			var ang := fposmod(d.angle(), TAU / 8.0)
			var ray: bool = d.length() > 18.0 and d.length() < 30.0 and (ang < 0.18 or ang > TAU / 8.0 - 0.18)
			if d.length() < 14.0 or ray:
				img.set_pixel(x, y, Color(1.0, 0.85, 0.3))
	return ImageTexture.create_from_image(img)


static func coin() -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(16, 16))
			if d < 14.0:
				img.set_pixel(x, y, Color(0.75, 0.55, 0.1) if d > 11.5 else Color(1.0, 0.82, 0.25))
	img.fill_rect(Rect2i(14, 8, 4, 16), Color(0.75, 0.55, 0.1))              # the slot of a coin
	return ImageTexture.create_from_image(img)


static func scrap() -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var c := Vector2(16, 16)
	for y in 32:
		for x in 32:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(c)
			var a := atan2(p.y - c.y, p.x - c.x)
			var teeth := 12.5 + 2.5 * (1.0 if sin(a * 8.0) > 0.0 else 0.0)    # a cog
			if d < teeth and d > 5.0:
				img.set_pixel(x, y, Color(0.72, 0.78, 0.86))
	return ImageTexture.create_from_image(img)
