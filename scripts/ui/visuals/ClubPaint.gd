extends RefCounted

## Low-level procedural raster helpers shared by the HD club art builders.
## All functions are static and work on RGBA8 Image buffers.

const TAU_F := TAU


static func hash2(x: int, y: int) -> float:
	var n := (x * 374761393 + y * 668265263) ^ 0x5bd1e995
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0x7fffffff) / 2147483647.0


static func tile_noise(u: float, v: float, cells: int, seed: int) -> float:
	var fx := u * float(cells)
	var fy := v * float(cells)
	var x0 := int(floor(fx))
	var y0 := int(floor(fy))
	var tx := fx - float(x0)
	var ty := fy - float(y0)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var xa := posmod(x0, cells)
	var xb := posmod(x0 + 1, cells)
	var ya := posmod(y0, cells)
	var yb := posmod(y0 + 1, cells)
	var n00 := hash2(xa + seed * 131, ya + seed * 197)
	var n10 := hash2(xb + seed * 131, ya + seed * 197)
	var n01 := hash2(xa + seed * 131, yb + seed * 197)
	var n11 := hash2(xb + seed * 131, yb + seed * 197)
	return lerpf(lerpf(n00, n10, tx), lerpf(n01, n11, tx), ty)


static func set_px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, col)


static func blend_px(img: Image, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	if col.a >= 0.999:
		img.set_pixel(x, y, col)
		return
	if col.a <= 0.001:
		return
	var prev := img.get_pixel(x, y)
	var out_a := col.a + prev.a * (1.0 - col.a)
	if out_a <= 0.0001:
		img.set_pixel(x, y, Color(0, 0, 0, 0))
		return
	var r := (col.r * col.a + prev.r * prev.a * (1.0 - col.a)) / out_a
	var g := (col.g * col.a + prev.g * prev.a * (1.0 - col.a)) / out_a
	var b := (col.b * col.a + prev.b * prev.a * (1.0 - col.a)) / out_a
	img.set_pixel(x, y, Color(r, g, b, out_a))


static func fill_rect(img: Image, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	var x1 := mini(img.get_width(), x0 + w)
	var y1 := mini(img.get_height(), y0 + h)
	for y in range(maxi(0, y0), y1):
		for x in range(maxi(0, x0), x1):
			if col.a >= 0.999:
				img.set_pixel(x, y, col)
			else:
				blend_px(img, x, y, col)


static func stroke_rect(img: Image, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	for x in range(x0, x0 + w):
		set_px(img, x, y0, col)
		set_px(img, x, y0 + h - 1, col)
	for y in range(y0, y0 + h):
		set_px(img, x0, y, col)
		set_px(img, x0 + w - 1, y, col)


static func round_rect_sdf(x: int, y: int, x0: int, y0: int, w: int, h: int, r: float) -> float:
	var half_w := float(w) * 0.5
	var half_h := float(h) * 0.5
	var px := float(x) + 0.5 - (float(x0) + half_w)
	var py := float(y) + 0.5 - (float(y0) + half_h)
	var rr := minf(r, minf(half_w, half_h))
	var qx := absf(px) - (half_w - rr)
	var qy := absf(py) - (half_h - rr)
	var outside := Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length()
	var inside := minf(maxf(qx, qy), 0.0)
	return outside + inside - rr


static func fill_round_rect(img: Image, x0: int, y0: int, w: int, h: int, r: float, col: Color) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			if round_rect_sdf(x, y, x0, y0, w, h, r) <= 0.5:
				if col.a >= 0.999:
					set_px(img, x, y, col)
				else:
					blend_px(img, x, y, col)


static func stroke_round_rect(img: Image, x0: int, y0: int, w: int, h: int, r: float, width: float, col: Color) -> void:
	for y in range(y0, y0 + h):
		for x in range(x0, x0 + w):
			var d := round_rect_sdf(x, y, x0, y0, w, h, r)
			if d <= 0.5 and d >= -width + 0.5:
				if col.a >= 0.999:
					set_px(img, x, y, col)
				else:
					blend_px(img, x, y, col)


static func fill_circle(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	var r2 := r * r
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r2:
				if col.a >= 0.999:
					set_px(img, x, y, col)
				else:
					blend_px(img, x, y, col)


static func stroke_circle(img: Image, cx: int, cy: int, r: int, col: Color, width: float = 1.5) -> void:
	var outer := float(r) + width * 0.5
	var inner := maxf(0.0, float(r) - width * 0.5)
	var ri := int(ceil(outer))
	for y in range(cy - ri, cy + ri + 1):
		for x in range(cx - ri, cx + ri + 1):
			var d := Vector2(float(x - cx), float(y - cy)).length()
			if d <= outer and d >= inner:
				if col.a >= 0.999:
					set_px(img, x, y, col)
				else:
					blend_px(img, x, y, col)


static func fill_ellipse(img: Image, cx: int, cy: int, rx: int, ry: int, col: Color) -> void:
	var rx2 := maxf(1.0, float(rx * rx))
	var ry2 := maxf(1.0, float(ry * ry))
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			var dx := float(x - cx)
			var dy := float(y - cy)
			if (dx * dx) / rx2 + (dy * dy) / ry2 <= 1.0:
				if col.a >= 0.999:
					set_px(img, x, y, col)
				else:
					blend_px(img, x, y, col)


static func fill_soft_ellipse(img: Image, cx: float, cy: float, rx: float, ry: float,
		col: Color, power: float = 1.8) -> void:
	var x0 := maxi(0, int(floor(cx - rx)))
	var x1 := mini(img.get_width() - 1, int(ceil(cx + rx)))
	var y0 := maxi(0, int(floor(cy - ry)))
	var y1 := mini(img.get_height() - 1, int(ceil(cy + ry)))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx := (float(x) + 0.5 - cx) / maxf(rx, 0.001)
			var dy := (float(y) + 0.5 - cy) / maxf(ry, 0.001)
			var d := sqrt(dx * dx + dy * dy)
			if d < 1.0:
				var a := pow(1.0 - d, power) * col.a
				blend_px(img, x, y, Color(col.r, col.g, col.b, a))


static func draw_line(img: Image, x0: int, y0: int, x1: int, y1: int, width: float, col: Color) -> void:
	var half := width * 0.5
	var xmin := maxi(0, int(floor(minf(x0, x1) - half - 1.0)))
	var xmax := mini(img.get_width() - 1, int(ceil(maxf(x0, x1) + half + 1.0)))
	var ymin := maxi(0, int(floor(minf(y0, y1) - half - 1.0)))
	var ymax := mini(img.get_height() - 1, int(ceil(maxf(y0, y1) + half + 1.0)))
	var dx := float(x1 - x0)
	var dy := float(y1 - y0)
	var len2 := maxf(0.0001, dx * dx + dy * dy)
	for y in range(ymin, ymax + 1):
		for x in range(xmin, xmax + 1):
			var px := float(x) + 0.5 - float(x0)
			var py := float(y) + 0.5 - float(y0)
			var t := clampf((px * dx + py * dy) / len2, 0.0, 1.0)
			var qx := px - dx * t
			var qy := py - dy * t
			if sqrt(qx * qx + qy * qy) <= half:
				if col.a >= 0.999:
					set_px(img, x, y, col)
				else:
					blend_px(img, x, y, col)


static func draw_arc(img: Image, cx: float, cy: float, r: float, a0: float, a1: float,
		width: float, col: Color) -> void:
	var half := width * 0.5
	var reach := r + half + 1.0
	var xmin := maxi(0, int(floor(cx - reach)))
	var xmax := mini(img.get_width() - 1, int(ceil(cx + reach)))
	var ymin := maxi(0, int(floor(cy - reach)))
	var ymax := mini(img.get_height() - 1, int(ceil(cy + reach)))
	var span := a1 - a0
	for y in range(ymin, ymax + 1):
		for x in range(xmin, xmax + 1):
			var dx := float(x) + 0.5 - cx
			var dy := float(y) + 0.5 - cy
			var d := sqrt(dx * dx + dy * dy)
			if absf(d - r) > half:
				continue
			var ang := atan2(dy, dx)
			if span >= TAU - 0.001 or fposmod(ang - a0, TAU) <= span:
				if col.a >= 0.999:
					set_px(img, x, y, col)
				else:
					blend_px(img, x, y, col)


static func build_canvas_texture(diff: Image, height: Image, spec: Image, bump_strength: float,
		spec_color: Color = Color(0.85, 0.90, 1.0, 1.0), shininess: float = 0.65) -> CanvasTexture:
	var normal := height_to_normal(height, bump_strength)
	var ct := CanvasTexture.new()
	ct.diffuse_texture = ImageTexture.create_from_image(diff)
	ct.normal_texture = ImageTexture.create_from_image(normal)
	ct.specular_texture = ImageTexture.create_from_image(spec)
	ct.specular_color = spec_color
	ct.specular_shininess = shininess
	ct.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return ct


static func height_to_normal(height: Image, strength: float) -> Image:
	var w := height.get_width()
	var h := height.get_height()
	var normal := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var ym := maxi(0, y - 1)
		var yp := mini(h - 1, y + 1)
		for x in w:
			var xm := maxi(0, x - 1)
			var xp := mini(w - 1, x + 1)
			var dx := (height.get_pixel(xp, y).r - height.get_pixel(xm, y).r) * strength
			var dy := (height.get_pixel(x, yp).r - height.get_pixel(x, ym).r) * strength
			var vec := Vector3(-dx, -dy, 1.0).normalized()
			normal.set_pixel(x, y, Color(vec.x * 0.5 + 0.5, vec.y * 0.5 + 0.5, vec.z * 0.5 + 0.5, 1.0))
	return normal
