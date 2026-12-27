extends RefCounted

## HD procedural furniture art for the venue: bar, cocktail tables, VIP
## banquettes, DJ booth and entrance runner. Every object returns a lit
## CanvasTexture (diffuse + normal + specular) plus an additive glow layer.

const P = preload("res://scripts/ui/visuals/ClubPaint.gd")
const HD := 2

const NEON_CYAN := Color("#38bdf8")
const NEON_MAGENTA := Color("#ff4fa8")
const NEON_LIME := Color("#a3e635")
const NEON_VIOLET := Color("#a855f7")
const NEON_AMBER := Color("#ffd166")
const BRASS := Color("#d4a14a")
const BRASS_HI := Color("#ffe19a")
const BRASS_DARK := Color("#7d5a27")


# --- Bar ---------------------------------------------------------------------

static func bar_textures(size_px: Vector2i) -> Dictionary:
	var w := maxi(64, size_px.x) * HD
	var h := maxi(32, size_px.y) * HD
	var diff := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var height := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var glow := Image.create(w, h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.45, 0.45, 0.45, 1.0))
	spec.fill(Color(0.32, 0.32, 0.32, 1.0))
	glow.fill(Color(0, 0, 0, 0))

	# Lacquered cabinet base with a cool steel bevel.
	P.fill_round_rect(diff, 2, 2, w - 4, h - 4, 11.0, Color("#10101f"))
	P.stroke_round_rect(diff, 2, 2, w - 4, h - 4, 11.0, 3.0, Color("#263252"))
	P.stroke_round_rect(spec, 2, 2, w - 4, h - 4, 11.0, 3.0, Color(0.80, 0.80, 0.80, 1.0))

	# --- Back bar recess ------------------------------------------------------
	var bx := int(round(float(w) * 0.035))
	var by := int(round(float(h) * 0.065))
	var bw := w - bx * 2
	var bh := int(round(float(h) * 0.44))
	P.fill_round_rect(diff, bx, by, bw, bh, 7.0, Color("#070a15"))
	P.fill_round_rect(height, bx, by, bw, bh, 7.0, Color(0.26, 0.26, 0.26, 1.0))
	P.stroke_round_rect(diff, bx, by, bw, bh, 7.0, 2.6, BRASS_DARK)
	P.stroke_round_rect(spec, bx, by, bw, bh, 7.0, 2.6, Color(0.92, 0.92, 0.92, 1.0))
	# Soft lit inner recess
	var inner_x0 := bx + 5
	var inner_x1 := bx + bw - 5
	for y in range(by + 5, by + bh - 5):
		for x in range(inner_x0, inner_x1):
			var t := float(x - inner_x0) / float(maxi(1, inner_x1 - inner_x0 - 1))
			var center_glow := 1.0 - absf(t - 0.5) * 1.4
			var c := Color("#070b17").lerp(Color("#101a32"), clampf(center_glow, 0.0, 1.0) * 0.85)
			diff.set_pixel(x, y, c)

	# Neon header strip inside the back bar
	var strip_x0 := inner_x0 + 6
	var strip_x1 := inner_x1 - 6
	var strip_y0 := by + 7
	for x in range(strip_x0, strip_x1):
		var t := float(x - strip_x0) / float(maxi(1, strip_x1 - strip_x0 - 1))
		var col: Color
		if t < 0.45:
			col = NEON_CYAN.lerp(NEON_VIOLET, t / 0.45)
		else:
			col = NEON_VIOLET.lerp(NEON_MAGENTA, (t - 0.45) / 0.55)
		P.fill_rect(diff, x, strip_y0, 1, 3, col.lightened(0.22))
		P.fill_rect(glow, x, strip_y0 - 1, 1, 5, Color(col.r, col.g, col.b, 0.92))
		P.fill_rect(height, x, strip_y0, 1, 3, Color(0.96, 0.96, 0.96, 1.0))
		P.fill_rect(spec, x, strip_y0, 1, 3, Color(0.98, 0.98, 0.98, 1.0))

	# Shelf and bottles
	var shelf_y := by + bh - 13
	P.fill_rect(diff, inner_x0, shelf_y, inner_x1 - inner_x0, 4, Color("#04060d"))
	P.fill_rect(diff, inner_x0, shelf_y, inner_x1 - inner_x0, 1, BRASS)
	P.fill_rect(spec, inner_x0, shelf_y, inner_x1 - inner_x0, 2, Color(0.95, 0.95, 0.95, 1.0))

	var bottle_colors := [
		Color("#22d3ee"), Color("#ff5ea8"), Color("#a3e635"), Color("#ffd166"),
		Color("#a855f7"), Color("#fb7185"), Color("#2dd4bf"), Color("#60a5fa"),
	]
	var bottle_pattern := [26, 33, 23, 30, 36, 25, 32, 27, 34, 22, 29, 31, 24, 28, 33, 26]
	var count := maxi(8, int((bw - 26) / 19))
	var span := float(bw - 36)
	for i in count:
		var cx := inner_x0 + 14 + int(round(float(i) * span / float(maxi(1, count - 1))))
		var col: Color = bottle_colors[i % bottle_colors.size()]
		var b_h := int(bottle_pattern[i % bottle_pattern.size()])
		b_h = mini(b_h, shelf_y - (by + 15))
		var bw_px := 11 if i % 3 != 1 else 12
		_draw_bottle(diff, height, spec, glow, cx, shelf_y, bw_px, b_h, col)

	# --- Counter top ----------------------------------------------------------
	var counter_y := int(round(float(h) * 0.50))
	var counter_h := int(round(float(h) * 0.30))
	var counter_x := 5
	var counter_w := w - 10
	for y in range(counter_y, counter_y + counter_h):
		var t := float(y - counter_y) / float(maxi(1, counter_h - 1))
		var base: Color
		if t < 0.22:
			base = Color("#835749").lerp(Color("#53312e"), t / 0.22)
		else:
			base = Color("#53312e").lerp(Color("#1d111b"), smoothstep(0.22, 1.0, t))
		for x in range(counter_x, counter_x + counter_w):
			if P.round_rect_sdf(x, y, counter_x, counter_y, counter_w, counter_h, 8.0) > 0.5:
				continue
			var grain := sin(float(x) * 0.13 + P.hash2(x * 3 + 5, y * 7 + 9) * 2.6) * 0.5 + 0.5
			var c := base.lightened((grain - 0.5) * 0.08)
			# long diagonal sheen
			var sheen := clampf(1.0 - absf((float(x) - float(w) * 0.62) * 0.018 - float(y - counter_y) * 0.025), 0.0, 1.0)
			c = c.lightened(sheen * 0.07)
			diff.set_pixel(x, y, c)
			height.set_pixel(x, y, Color(0.88, 0.88, 0.88, 1.0))
			spec.set_pixel(x, y, Color(0.90, 0.90, 0.90, 1.0))
	# Brass edges on the counter
	P.fill_rect(diff, counter_x + 8, counter_y, counter_w - 16, 2, BRASS_HI)
	P.fill_rect(diff, counter_x + 6, counter_y + counter_h - 2, counter_w - 12, 2, Color("#9a7134"))
	P.fill_rect(spec, counter_x + 8, counter_y, counter_w - 16, 2, Color(1, 1, 1, 1))
	P.fill_rect(glow, counter_x + 10, counter_y, counter_w - 20, 1, Color(0.95, 0.78, 0.42, 0.45))

	# Taps in the centre, cocktails at the corners.
	var tap_y := counter_y + int(round(float(counter_h) * 0.70))
	for i in 3:
		var tx := w / 2 + (i - 1) * 17
		_draw_tap(diff, height, spec, glow, tx, tap_y)
	var glass_y := counter_y + int(round(float(counter_h) * 0.78))
	_draw_cocktail(diff, height, spec, glow, int(round(float(w) * 0.17)), glass_y, Color("#22d3ee"), 1.0)
	_draw_cocktail(diff, height, spec, glow, int(round(float(w) * 0.79)), glass_y, Color("#ff5ea8"), 1.0)
	_draw_cocktail(diff, height, spec, glow, int(round(float(w) * 0.865)), glass_y, Color("#ffd166"), 1.0)

	# --- Fluted front apron ---------------------------------------------------
	var apron_y := counter_y + counter_h
	var apron_h := h - apron_y - 5
	P.fill_round_rect(diff, 5, apron_y, w - 10, apron_h, 6.0, Color("#17122b"))
	for y in range(apron_y, apron_y + apron_h):
		for x in range(8, w - 8):
			if P.round_rect_sdf(x, y, 5, apron_y, w - 10, apron_h, 6.0) > 0.5:
				continue
			var rib := 0.5 + 0.5 * cos(float(x - 8) / 8.0 * TAU)
			var c := Color("#110e21").lerp(Color("#2e204f"), pow(rib, 1.4) * 0.85)
			diff.set_pixel(x, y, c)
			height.set_pixel(x, y, Color(0.48 + rib * 0.22, 0.48 + rib * 0.22, 0.48 + rib * 0.22, 1.0))
			spec.set_pixel(x, y, Color(0.42, 0.42, 0.42, 1.0))
	P.fill_rect(diff, 8, apron_y, w - 16, 2, Color("#a77c39"))
	P.fill_rect(diff, 8, apron_y + 2, w - 16, 1, Color("#513616"))

	# Magenta under-counter LED strip.
	var under_y := h - 10
	for x in range(14, w - 14):
		var t := float(x - 14) / float(maxi(1, w - 29))
		var col := NEON_MAGENTA.lerp(Color("#ff8a4c"), 0.35 + 0.25 * sin(t * PI))
		P.fill_rect(diff, x, under_y, 1, 3, col.lightened(0.55))
		P.fill_rect(glow, x, under_y - 2, 1, 6, Color(col.r, col.g, col.b, 0.95))
		P.fill_rect(height, x, under_y - 1, 1, 5, Color(0.95, 0.95, 0.95, 1.0))
		P.fill_rect(spec, x, under_y, 1, 3, Color(1, 1, 1, 1))
	# Small brass feet / brackets underneath.
	for fx in [int(w * 0.14), int(w * 0.5), int(w * 0.86)]:
		P.fill_rect(diff, fx - 5, h - 8, 10, 3, BRASS_DARK)
		P.fill_rect(diff, fx - 4, h - 8, 8, 1, BRASS_HI)

	# Cyan edge glints on the cabinet corners.
	P.stroke_round_rect(diff, 4, 4, w - 8, h - 8, 9.0, 1.5, Color(0.22, 0.74, 0.97, 0.38))
	for seg in [[8, 10, 26, 2], [w - 34, 10, 26, 2], [6, 22, 2, 16], [w - 8, 22, 2, 16]]:
		P.fill_rect(glow, int(seg[0]), int(seg[1]), int(seg[2]), int(seg[3]), Color(0.25, 0.82, 1.0, 0.72))
		P.fill_rect(diff, int(seg[0]), int(seg[1]), int(seg[2]), int(seg[3]), Color("#9be8ff"))

	var result := {
		"canvas": P.build_canvas_texture(diff, height, spec, 2.4, Color(0.86, 0.90, 1.0), 0.72),
		"glow": ImageTexture.create_from_image(glow),
	}
	return result


static func _draw_bottle(diff: Image, height: Image, spec: Image, glow: Image,
		cx: int, base_y: int, pw: int, total_h: int, col: Color) -> void:
	var body_h := maxi(10, total_h - 11)
	var body_y := base_y - body_h
	var body_x := cx - pw / 2
	# Body silhouette + shoulders
	P.fill_round_rect(diff, body_x, body_y, pw, body_h, float(pw) * 0.28, col.darkened(0.16))
	P.fill_rect(diff, body_x + 1, body_y + 2, pw - 2, body_h - 4, col)
	# Liquid glow core
	P.fill_rect(diff, body_x + 2, body_y + 3, pw - 4, body_h - 7, col.lightened(0.16))
	P.fill_rect(diff, body_x + 1, body_y + 1, 2, body_h - 2, col.lightened(0.42))
	P.fill_rect(diff, body_x + pw - 3, body_y + 2, 2, body_h - 4, col.darkened(0.42))
	# Cream label with a tiny accent band.
	var label_y := body_y + int(float(body_h) * 0.48)
	P.fill_rect(diff, body_x + 1, label_y, pw - 2, maxi(3, body_h / 4), Color("#f4ead6"))
	P.fill_rect(diff, body_x + 2, label_y + 1, pw - 4, 1, col.darkened(0.25))
	# Neck and foil cap
	P.fill_rect(diff, cx - 2, body_y - 9, 4, 10, col.darkened(0.1))
	P.fill_rect(diff, cx - 2, body_y - 9, 1, 10, col.lightened(0.4))
	P.fill_rect(diff, cx - 2, body_y - 12, 4, 4, Color("#e6c16a") if col.g > 0.5 else Color("#d8b06a"))
	P.fill_rect(diff, cx - 1, body_y - 12, 1, 3, Color("#fff1c2"))
	# Spec / height / glow
	P.fill_round_rect(spec, body_x, body_y, pw, body_h, float(pw) * 0.28, Color(0.94, 0.94, 0.94, 1.0))
	P.fill_round_rect(height, body_x, body_y, pw, body_h, float(pw) * 0.28, Color(0.88, 0.88, 0.88, 1.0))
	P.fill_rect(height, cx - 2, body_y - 9, 4, 10, Color(0.9, 0.9, 0.9, 1.0))
	P.fill_round_rect(glow, body_x + 2, body_y + 3, pw - 4, body_h - 6, 2.0,
		Color(col.r, col.g, col.b, 0.42))
	P.fill_rect(glow, cx - 1, body_y + 4, 2, body_h - 9, Color(1.0, 1.0, 1.0, 0.38))


static func _draw_cocktail(diff: Image, height: Image, spec: Image, glow: Image,
		cx: int, base_y: int, liquid: Color, scale_px: float) -> void:
	var u := maxf(0.75, scale_px)
	var bowl_h := int(round(8.0 * u))
	var bowl_w := int(round(10.0 * u))
	# stem + foot
	P.fill_rect(diff, cx - 1, base_y - bowl_h, 2, bowl_h, Color("#d9e6f5"))
	P.fill_rect(diff, cx - int(round(3.0 * u)), base_y - 1, int(round(6.0 * u)) + 1, 1, Color("#c7d7ea"))
	# coupe bowl (tapered)
	var top_y := base_y - bowl_h - int(round(5.0 * u))
	for i in bowl_h:
		var w_here := maxi(2, int(round(float(bowl_w) * (1.0 - float(i) / float(bowl_h)) * 0.86)))
		var y := top_y + i
		P.fill_rect(diff, cx - w_here / 2, y, w_here, 1, Color(liquid.r, liquid.g, liquid.b, 0.92).lightened(0.12))
		P.fill_rect(spec, cx - w_here / 2, y, w_here, 1, Color(0.92, 0.92, 0.92, 1.0))
	# rim + highlight + garnish pick
	P.fill_rect(diff, cx - bowl_w / 2, top_y, bowl_w, 1, Color("#f1f7ff"))
	P.fill_rect(diff, cx - bowl_w / 2 + 1, top_y, 1, 1, Color("#ffffff"))
	P.fill_rect(diff, cx + 2, top_y - int(round(5.0 * u)), 1, int(round(6.0 * u)), Color("#f7e7c0"))
	P.fill_rect(glow, cx - bowl_w / 2, top_y + 1, bowl_w, bowl_h, Color(liquid.r, liquid.g, liquid.b, 0.42))
	P.fill_soft_ellipse(glow, float(cx), float(top_y + bowl_h * 0.5), float(bowl_w) * 0.9,
		float(bowl_h) * 1.4, Color(liquid.r, liquid.g, liquid.b, 0.30), 1.7)


static func _draw_tap(diff: Image, height: Image, spec: Image, glow: Image,
		cx: int, base_y: int) -> void:
	# tower body
	P.fill_rect(diff, cx - 3, base_y - 15, 6, 15, Color("#8f9db5"))
	P.fill_rect(diff, cx - 3, base_y - 15, 2, 15, Color("#eef5ff"))
	P.fill_rect(diff, cx + 1, base_y - 15, 2, 15, Color("#536079"))
	P.fill_round_rect(diff, cx - 5, base_y - 4, 10, 4, 2.0, BRASS)
	P.fill_rect(diff, cx - 5, base_y - 4, 10, 1, BRASS_HI)
	# tap handle
	P.fill_round_rect(diff, cx - 2, base_y - 21, 4, 7, 2.0, Color("#161a28"))
	P.fill_rect(diff, cx - 2, base_y - 21, 4, 2, BRASS_HI)
	P.fill_rect(diff, cx - 3, base_y - 11, 6, 2, Color("#c8d5e8"))
	P.fill_rect(spec, cx - 3, base_y - 21, 6, 21, Color(0.95, 0.95, 0.95, 1.0))
	P.fill_rect(height, cx - 3, base_y - 21, 6, 21, Color(0.92, 0.92, 0.92, 1.0))
	P.fill_rect(glow, cx - 2, base_y - 18, 4, 2, Color(0.95, 0.86, 0.6, 0.45))


# --- Table -------------------------------------------------------------------

static func table_textures(size_px: Vector2i) -> Dictionary:
	var w := maxi(32, size_px.x) * HD
	var h := maxi(32, size_px.y) * HD
	var diff := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var height := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var glow := Image.create(w, h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.42, 0.42, 0.42, 1.0))
	spec.fill(Color(0.30, 0.30, 0.30, 1.0))
	glow.fill(Color(0, 0, 0, 0))

	var cx := w * 0.5
	var cy := h * 0.5
	var unit := float(w) / 128.0

	# Soft contact shadow / floor medallion
	P.fill_soft_ellipse(diff, cx + 1.0 * unit, cy + 3.0 * unit, 62.0 * unit, 58.0 * unit,
		Color(0.0, 0.0, 0.02, 0.42), 1.25)

	# Broken lime reactor arcs around the table on the floor.
	var arc_specs := [
		[58.0, -0.35, 0.75, 2.0, 0.78],
		[58.0, 1.65, 2.55, 2.0, 0.62],
		[58.0, 3.55, 4.35, 2.0, 0.72],
		[50.5, 0.55, 1.30, 1.4, 0.40],
		[50.5, 2.80, 3.55, 1.4, 0.40],
		[50.5, 4.75, 5.40, 1.4, 0.42],
	]
	for a in arc_specs:
		var rr: float = float(a[0]) * unit
		var gh := Color(0.64, 0.90, 0.21, float(a[4]))
		P.draw_arc(glow, cx, cy, rr, float(a[1]), float(a[2]), float(a[3]) * unit, gh)
		P.draw_arc(glow, cx, cy, rr, float(a[1]), float(a[1]) + 0.06, 4.2 * unit, Color(0.92, 1.0, 0.7, float(a[4])))
		P.draw_arc(diff, cx, cy, rr, float(a[1]), float(a[2]), maxf(1.0, 1.1 * unit), Color(0.58, 0.82, 0.2, 0.5))

	# Four lounge chairs at the compass points (aligned with seating slots).
	_draw_chair(diff, height, spec, glow, int(cx - 24.0 * unit), int(8.0 * unit), int(48.0 * unit), int(21.0 * unit), true, false, unit)
	_draw_chair(diff, height, spec, glow, int(cx - 24.0 * unit), int(h - 29.0 * unit), int(48.0 * unit), int(21.0 * unit), true, true, unit)
	_draw_chair(diff, height, spec, glow, int(8.0 * unit), int(cy - 24.0 * unit), int(21.0 * unit), int(48.0 * unit), false, false, unit)
	_draw_chair(diff, height, spec, glow, int(w - 29.0 * unit), int(cy - 24.0 * unit), int(21.0 * unit), int(48.0 * unit), false, true, unit)

	# Round walnut table with brass and lime inlay.
	P.fill_circle(diff, int(cx), int(cy + 2.0 * unit), int(31.0 * unit), Color(0.03, 0.02, 0.04, 0.55))
	var tr := int(30.0 * unit)
	for y in range(int(cy) - tr, int(cy) + tr + 1):
		for x in range(int(cx) - tr, int(cx) + tr + 1):
			var dx := float(x) - cx
			var dy := float(y) - cy
			var d := sqrt(dx * dx + dy * dy)
			if d > float(tr):
				continue
			var light_t := clampf(0.52 + (-dx - dy) / float(tr * 3) * 0.42, 0.0, 1.0)
			var grain := sin(d * 0.6 + P.hash2(x / 2 + 5, y / 2 + 9) * 2.4) * 0.5 + 0.5
			var base := Color("#35201c").lerp(Color("#6b4533"), light_t)
			base = base.lightened((grain - 0.5) * 0.09)
			diff.set_pixel(x, y, base)
			var hv := clampf(0.66 + light_t * 0.22 + (1.0 - d / float(tr)) * 0.07, 0.0, 1.0)
			height.set_pixel(x, y, Color(hv, hv, hv, 1.0))
			spec.set_pixel(x, y, Color(0.95, 0.95, 0.95, 1.0))
	P.stroke_circle(diff, int(cx), int(cy), tr, Color("#e0b45c"), 2.6 * unit)
	P.stroke_circle(diff, int(cx), int(cy), int(22.0 * unit), Color("#a8df3e"), 1.5 * unit)
	P.stroke_circle(glow, int(cx), int(cy), int(22.0 * unit), Color(0.62, 0.90, 0.23, 0.65), 2.0 * unit)
	# Glossy specular crescent
	P.draw_arc(diff, cx, cy, 24.5 * unit, -2.60, -1.55, 2.2 * unit, Color(1.0, 0.94, 0.82, 0.30))

	# Warm lantern glow pooled over the tabletop (kept soft so the walnut and
	# brass stay visible instead of clipping to white under bloom).
	P.fill_soft_ellipse(glow, cx, cy, 30.0 * unit, 30.0 * unit, Color(1.0, 0.68, 0.28, 0.20), 1.8)
	# Central brass lantern / candle
	P.fill_circle(diff, int(cx), int(cy), int(8.0 * unit), Color("#2a1a14"))
	P.fill_circle(diff, int(cx), int(cy), int(6.5 * unit), BRASS)
	P.fill_circle(diff, int(cx), int(cy), int(4.6 * unit), Color("#ffdf8f"))
	P.fill_circle(diff, int(cx), int(cy + 0.6 * unit), int(2.2 * unit), Color("#fff3cc"))
	P.fill_circle(glow, int(cx), int(cy), int(5.2 * unit), Color(1.0, 0.84, 0.42, 0.62))
	P.fill_circle(spec, int(cx), int(cy), int(8.0 * unit), Color(1, 1, 1, 1))

	# Cocktails on the tabletop
	_draw_cocktail(diff, height, spec, glow, int(cx - 15.0 * unit), int(cy + 13.0 * unit), Color("#22d3ee"), 0.78 * unit)
	_draw_cocktail(diff, height, spec, glow, int(cx + 15.0 * unit), int(cy + 9.0 * unit), Color("#ff5ea8"), 0.78 * unit)

	return {
		"canvas": P.build_canvas_texture(diff, height, spec, 2.3, Color(0.90, 0.92, 1.0), 0.72),
		"glow": ImageTexture.create_from_image(glow),
	}


static func _draw_chair(diff: Image, height: Image, spec: Image, glow: Image,
		x0: int, y0: int, cw: int, ch: int, horizontal: bool, facing_down: bool, unit: float) -> void:
	var r := float(mini(cw, ch)) * 0.44
	# dark walnut shell
	P.fill_round_rect(diff, x0, y0, cw, ch, r, Color("#0e1424"))
	P.stroke_round_rect(diff, x0, y0, cw, ch, r, 2.0 * unit, Color("#31405f"))
	# Plush cushion inset
	var pad := int(round(3.0 * unit))
	P.fill_round_rect(diff, x0 + pad, y0 + pad, cw - pad * 2, ch - pad * 2, maxf(3.0, r - float(pad)), Color("#223a5c"))
	# Cushion gradient + piping
	var shine_x0 := x0 + pad + 2
	var shine_y0 := y0 + pad + 2
	if horizontal:
		P.fill_rect(diff, shine_x0, shine_y0, cw - pad * 2 - 4, maxi(1, int(2.0 * unit)), Color("#3f6394"))
		P.fill_rect(diff, shine_x0, y0 + ch - pad - int(4.0 * unit), cw - pad * 2 - 4, maxi(1, int(2.0 * unit)), Color("#14243f"))
	else:
		P.fill_rect(diff, shine_x0, shine_y0, maxi(1, int(2.0 * unit)), ch - pad * 2 - 4, Color("#3f6394"))
		P.fill_rect(diff, x0 + cw - pad - int(4.0 * unit), shine_y0, maxi(1, int(2.0 * unit)), ch - pad * 2 - 4, Color("#14243f"))
	# Lime accent piping on outer back edge
	var accent := Color(0.64, 0.90, 0.21, 0.88)
	var outer_y := y0 + 1 if not facing_down else y0 + ch - 2
	var outer_x := x0 + 1 if not facing_down else x0 + cw - 2
	if horizontal:
		P.fill_rect(diff, x0 + int(6.0 * unit), outer_y, cw - int(12.0 * unit), maxi(1, int(1.5 * unit)), accent)
		P.fill_rect(glow, x0 + int(8.0 * unit), outer_y - int(1.0 * unit), cw - int(16.0 * unit), maxi(2, int(3.0 * unit)), Color(0.58, 0.88, 0.20, 0.55))
	else:
		P.fill_rect(diff, outer_x, y0 + int(6.0 * unit), maxi(1, int(1.5 * unit)), ch - int(12.0 * unit), accent)
		P.fill_rect(glow, outer_x - int(1.0 * unit), y0 + int(8.0 * unit), maxi(2, int(3.0 * unit)), ch - int(16.0 * unit), Color(0.58, 0.88, 0.20, 0.55))
	P.fill_round_rect(height, x0, y0, cw, ch, r, Color(0.82, 0.82, 0.82, 1.0))
	P.fill_round_rect(spec, x0 + pad, y0 + pad, cw - pad * 2, ch - pad * 2, maxf(3.0, r - float(pad)), Color(0.56, 0.56, 0.56, 1.0))


# --- VIP booth ---------------------------------------------------------------

static func vip_textures(size_px: Vector2i) -> Dictionary:
	var w := maxi(96, size_px.x) * HD
	var h := maxi(64, size_px.y) * HD
	var u := float(w) / 192.0
	var diff := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var height := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var glow := Image.create(w, h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.42, 0.42, 0.42, 1.0))
	spec.fill(Color(0.28, 0.28, 0.28, 1.0))
	glow.fill(Color(0, 0, 0, 0))

	var cx := w * 0.5
	# Contact shadow under the whole booth.
	P.fill_soft_ellipse(diff, cx, float(h) * 0.72, 90.0 * u, 52.0 * u,
		Color(0.010, 0.004, 0.030, 0.58), 1.35)
	P.fill_soft_ellipse(glow, cx, float(h) * 0.66, 84.0 * u, 48.0 * u,
		Color(1.0, 0.24, 0.62, 0.16), 1.8)

	# --- U-shaped tufted banquette shell -------------------------------------
	var bx := int(round(8.0 * u))
	var by := int(round(7.0 * u))
	var bw := w - bx * 2
	var back_h := int(round(36.0 * u))
	var arm_w := int(round(30.0 * u))
	var arm_y := by + back_h - int(round(8.0 * u))
	var arm_h := h - arm_y - int(round(9.0 * u))

	var wine_dark := Color("#320a2b")
	var wine_mid := Color("#75134d")
	var wine_hi := Color("#c72880")
	var wine_spec := Color("#ff7cc0")

	# Outer lacquered frame pieces (back, left, right).
	P.fill_round_rect(diff, bx, by, bw, back_h + 12, 13.0 * u, Color("#150c25"))
	P.fill_round_rect(diff, bx, arm_y, arm_w, arm_h, 12.0 * u, Color("#150c25"))
	P.fill_round_rect(diff, w - bx - arm_w, arm_y, arm_w, arm_h, 12.0 * u, Color("#150c25"))
	P.fill_round_rect(height, bx, by, bw, back_h + 12, 13.0 * u, Color(0.38, 0.38, 0.38, 1.0))
	P.fill_round_rect(height, bx, arm_y, arm_w, arm_h, 12.0 * u, Color(0.38, 0.38, 0.38, 1.0))
	P.fill_round_rect(height, w - bx - arm_w, arm_y, arm_w, arm_h, 12.0 * u, Color(0.38, 0.38, 0.38, 1.0))

	# Padded backrest: channel-tufted velvet.
	var pad := int(round(5.0 * u))
	var ix := bx + pad
	var iw := bw - pad * 2
	var iy := by + pad
	var ih := back_h - pad + 2
	var channels := 9
	for y in range(iy, iy + ih):
		var fy := float(y - iy) / float(maxi(1, ih - 1))
		var top_light := 1.0 - smoothstep(0.0, 0.55, fy) * 0.42
		for x in range(ix, ix + iw):
			if P.round_rect_sdf(x, y, bx + 2, by + 2, bw - 4, back_h + 8, 11.0 * u) > 0.5:
				continue
			var ft := float(x - ix) / float(iw) * float(channels)
			var puff := sin(fposmod(ft, 1.0) * PI)
			var seam := puff < 0.18
			var c := wine_dark.lerp(wine_mid, puff)
			c = c.lerp(wine_hi, pow(puff, 2.2) * 0.72)
			c = c.lerp(Color("#f6a6d2"), pow(puff, 7.0) * 0.24)
			# velvet top sheen + woven grain
			var n := P.hash2(x * 3 + 7, y * 5 + 11)
			c = c.lightened((top_light - 1.0) * 0.55 + (n - 0.5) * 0.05)
			if seam:
				c = c.darkened(0.46)
			diff.set_pixel(x, y, c)
			var hv := 0.34 + puff * 0.38 + (n - 0.5) * 0.04
			height.set_pixel(x, y, Color(hv, hv, hv, 1.0))
			var sp := 0.22 + pow(puff, 2.4) * 0.42
			spec.set_pixel(x, y, Color(sp, sp, sp, 1.0))

	# Gold tacks at every channel seam along the backrest crest.
	for i in range(1, channels):
		var tx := ix + int(round(float(iw) * float(i) / float(channels)))
		var ty := iy + int(round(5.0 * u))
		P.fill_circle(diff, tx, ty, maxi(1, int(round(2.0 * u))), Color("#f6d27e"))
		P.fill_circle(spec, tx, ty, maxi(1, int(round(2.0 * u))), Color(0.96, 0.96, 0.96, 1.0))

	# Arm cushions: vertical puffs facing the table.
	var arm_inner := 5
	for side in 2:
		var ax := bx + pad if side == 0 else w - bx - arm_w + pad
		var aw := arm_w - pad * 2
		for y in range(arm_y + arm_inner, arm_y + arm_h - arm_inner):
			var fy := float(y - (arm_y + arm_inner)) / float(maxi(1, arm_h - arm_inner * 2 - 1))
			for x in range(ax, ax + aw):
				if P.round_rect_sdf(x, y, ax - 2, arm_y + 1, aw + 4, arm_h - 2, 9.0 * u) > 0.5:
					continue
				var fx := float(x - ax) / float(maxi(1, aw - 1))
				# Rounded bolster shape: brightest on the inner third.
				var across := fx if side == 0 else 1.0 - fx
				var puff := pow(clampf(sin(fposmod(fy * 2.0, 1.0) * PI), 0.0, 1.0), 0.7)
				var body := pow(clampf(sin(across * PI), 0.0, 1.0), 0.85)
				var n := P.hash2(x * 5 + side * 31, y * 7 + 3)
				var c := wine_dark.lerp(wine_mid, body)
				c = c.lerp(wine_hi, pow(body, 2.4) * (0.35 + 0.35 * puff))
				c = c.lightened((n - 0.5) * 0.05)
				if sin(fposmod(fy * 2.0, 1.0) * PI) < 0.10:
					c = c.darkened(0.34)
				diff.set_pixel(x, y, c)
				var hv := 0.32 + body * 0.42
				height.set_pixel(x, y, Color(hv, hv, hv, 1.0))
				var sp := 0.20 + pow(body, 2.0) * 0.45
				spec.set_pixel(x, y, Color(sp, sp, sp, 1.0))

	# Brass piping around the outer silhouette + pink neon crest.
	var brass_w := maxf(1.8, 2.1 * u)
	P.stroke_round_rect(diff, bx, by, bw, back_h + 12, 13.0 * u, brass_w, Color("#b5893f"))
	P.stroke_round_rect(diff, bx, arm_y, arm_w, arm_h, 12.0 * u, brass_w, Color("#c79a48"))
	P.stroke_round_rect(diff, w - bx - arm_w, arm_y, arm_w, arm_h, 12.0 * u, brass_w, Color("#c79a48"))
	P.stroke_round_rect(spec, bx, by, bw, back_h + 12, 13.0 * u, brass_w, Color(0.95, 0.95, 0.95, 1.0))
	P.stroke_round_rect(spec, bx, arm_y, arm_w, arm_h, 12.0 * u, brass_w, Color(0.95, 0.95, 0.95, 1.0))
	P.stroke_round_rect(spec, w - bx - arm_w, arm_y, arm_w, arm_h, 12.0 * u, brass_w, Color(0.95, 0.95, 0.95, 1.0))
	var crest_y := by + int(round(2.0 * u))
	var crest_x0 := bx + int(round(18.0 * u))
	var crest_w := bw - int(round(36.0 * u))
	P.fill_rect(diff, crest_x0, crest_y, crest_w, maxi(1, int(round(2.0 * u))), Color("#ffa3d4"))
	P.fill_rect(glow, crest_x0, crest_y - int(round(1.0 * u)), crest_w, maxi(2, int(round(4.0 * u))),
		Color(1.0, 0.36, 0.72, 0.95))
	# Arm neon lip glow along the outer edge
	for side in 2:
		var gx := bx + 1 if side == 0 else w - bx - int(round(3.0 * u))
		P.fill_rect(glow, gx, arm_y + int(round(10.0 * u)), maxi(2, int(round(3.0 * u))),
			arm_h - int(round(20.0 * u)), Color(1.0, 0.30, 0.68, 0.80))
	# Warm under-booth pools
	P.fill_soft_ellipse(glow, cx, float(arm_y + arm_h) - 2.0 * u, 86.0 * u, 16.0 * u,
		Color(1.0, 0.32, 0.62, 0.34), 1.7)
	P.fill_soft_ellipse(glow, cx, float(by + back_h) * 0.55, 74.0 * u, 26.0 * u,
		Color(1.0, 0.30, 0.70, 0.22), 1.8)

	# Central VIP crest medallion on the backrest.
	var med_y := by + int(round(back_h * 0.56))
	P.fill_circle(diff, int(cx), med_y, int(round(10.0 * u)), Color("#120a20"))
	P.stroke_circle(diff, int(cx), med_y, int(round(10.0 * u)), Color("#e5bb65"), maxf(1.6, 2.2 * u))
	P.fill_circle(diff, int(cx), med_y, int(round(3.4 * u)), Color("#ff5fa8"))
	P.fill_circle(diff, int(cx), med_y, int(round(1.6 * u)), Color("#ffe0f0"))
	var dp := int(round(6.5 * u))
	for i in 4:
		var ang := float(i) * TAU * 0.25 + PI * 0.25
		var px := int(cx + cos(ang) * float(dp))
		var py := int(med_y + sin(ang) * float(dp))
		P.fill_circle(diff, px, py, maxi(1, int(round(1.2 * u))), Color("#ffe19a"))
	P.fill_soft_ellipse(glow, cx, float(med_y), 18.0 * u, 15.0 * u, Color(1.0, 0.45, 0.72, 0.55), 1.8)
	P.stroke_circle(spec, int(cx), med_y, int(round(10.0 * u)), Color(0.95, 0.95, 0.95, 1.0), 2.0 * u)

	# --- Smoked-glass VIP table ----------------------------------------------
	var ty := float(h) * 0.655
	var trx := 35.0 * u
	var try_ := 21.0 * u
	P.fill_soft_ellipse(diff, cx, ty + 4.0 * u, trx + 5.0 * u, try_ + 5.0 * u,
		Color(0.01, 0.0, 0.03, 0.62), 1.4)
	# Brass outer ring (fill + inner glass fill).
	for pass_i in 2:
		var rx := trx if pass_i == 0 else trx - 2.6 * u
		var ry := try_ if pass_i == 0 else try_ - 2.6 * u
		var x0 := maxi(0, int(floor(cx - rx)))
		var x1 := mini(w - 1, int(ceil(cx + rx)))
		var y0 := maxi(0, int(floor(ty - ry)))
		var y1 := mini(h - 1, int(ceil(ty + ry)))
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var dx := (float(x) + 0.5 - cx) / rx
				var dy := (float(y) + 0.5 - ty) / ry
				var d := sqrt(dx * dx + dy * dy)
				if d > 1.0:
					continue
				if pass_i == 0:
					var ring_light := clampf(0.55 - dx * 0.35 - dy * 0.4, 0.0, 1.0)
					diff.set_pixel(x, y, Color("#9a7438").lerp(Color("#ffe09a"), ring_light))
					height.set_pixel(x, y, Color(0.92, 0.92, 0.92, 1.0))
					spec.set_pixel(x, y, Color(0.96, 0.96, 0.96, 1.0))
				else:
					var sheen := clampf(0.52 - dx * 0.55 - dy * 0.35 + sin(d * 7.0) * 0.06, 0.0, 1.0)
					var n := P.hash2(x * 3 + 9, y * 5 + 13)
					var c := Color("#0a0718").lerp(Color("#251a44"), sheen)
					c = c.lightened((n - 0.5) * 0.05)
					diff.set_pixel(x, y, c)
					height.set_pixel(x, y, Color(0.74, 0.74, 0.74, 1.0))
					spec.set_pixel(x, y, Color(0.96, 0.96, 0.96, 1.0))
	# Neon pink inlay line on the table glass.
	P.draw_arc(glow, cx, ty, trx * 0.76, PI * 0.08, PI * 0.92, 2.6 * u, Color(1.0, 0.42, 0.74, 0.62))
	P.draw_arc(diff, cx, ty, trx * 0.76, PI * 0.08, PI * 0.92, 1.3 * u, Color(0.98, 0.62, 0.82, 0.70))
	# Diagonal glass highlight
	P.draw_arc(diff, cx, ty, trx * 0.72, -2.55, -1.95, 2.4 * u, Color(1.0, 0.95, 0.98, 0.20))

	# Champagne bucket + bottle in the middle of the table.
	var by_c := int(round(ty - 2.0 * u))
	var bucket_w := int(round(15.0 * u))
	var bucket_h := int(round(15.0 * u))
	var bucket_x := int(round(cx)) - bucket_w / 2
	P.fill_ellipse(diff, int(round(cx)), by_c + int(round(3.0 * u)), bucket_w, int(round(4.0 * u)),
		Color(0.02, 0.0, 0.05, 0.5))
	P.fill_round_rect(diff, bucket_x, by_c - bucket_h + 4, bucket_w, bucket_h, 4.0 * u, Color("#93a3bd"))
	P.fill_round_rect(diff, bucket_x + 2, by_c - bucket_h + 6, bucket_w - 4, bucket_h - 5, 3.0 * u, Color("#dbe7f7"))
	P.fill_rect(diff, bucket_x + 3, by_c - bucket_h + 7, maxi(1, int(round(2.0 * u))),
		bucket_h - 8, Color("#ffffff"))
	P.fill_rect(diff, bucket_x, by_c + 1, bucket_w, maxi(1, int(round(2.0 * u))), Color("#5d6a84"))
	P.fill_rect(diff, bucket_x, by_c - bucket_h + 4, bucket_w, maxi(1, int(round(1.5 * u))), Color("#f4f8ff"))
	# Gold champagne bottle tilting out of the ice.
	var bottle_x := int(round(cx - 1.0 * u))
	for i in 16:
		var t := float(i) / 15.0
		var bxw := int(round(3.2 * u - t * 1.1 * u))
		var yy := by_c - int(round(bucket_h - 6.0 * u)) - i
		var col := Color("#1c3b2a")
		if i < 6:
			col = Color("#1c3b2a")
		elif i < 10:
			col = Color("#d7b25a")
		elif i < 14:
			col = Color("#1c3b2a")
		else:
			col = Color("#f2cf6a")
		P.fill_rect(diff, bottle_x - bxw + i / 5, yy, bxw * 2, 1, col)
	P.fill_rect(diff, bottle_x - int(round(2.0 * u)), by_c - int(round(bucket_h - 4.0 * u)) - 17,
		maxi(1, int(round(2.0 * u))), 3, Color("#fff0b8"))
	# Two champagne flutes.
	_draw_flute(diff, spec, glow, int(round(cx - 19.0 * u)), by_c + int(round(6.0 * u)), 0.72 * u)
	_draw_flute(diff, spec, glow, int(round(cx + 19.0 * u)), by_c + int(round(5.0 * u)), 0.72 * u)
	# Candle glow + champagne sparkle.
	P.fill_soft_ellipse(glow, cx, ty - 4.0 * u, 26.0 * u, 17.0 * u, Color(1.0, 0.72, 0.32, 0.40), 1.7)
	P.fill_circle(glow, bottle_x, by_c - int(round(bucket_h - 2.0 * u)) - 18, maxi(2, int(round(4.0 * u))),
		Color(1.0, 0.86, 0.45, 0.72))

	return {
		"canvas": P.build_canvas_texture(diff, height, spec, 2.4, Color(0.92, 0.88, 1.0), 0.74),
		"glow": ImageTexture.create_from_image(glow),
	}


static func _draw_flute(diff: Image, spec: Image, glow: Image, cx: int, base_y: int, u: float) -> void:
	var stem_h := int(round(11.0 * u))
	var bowl_h := int(round(8.0 * u))
	var bowl_w := int(round(5.0 * u))
	P.fill_rect(diff, cx, base_y - stem_h, maxi(1, int(round(u))), stem_h, Color("#dfe9fa"))
	P.fill_rect(diff, cx - int(round(2.0 * u)), base_y - 1, int(round(4.0 * u)) + 1, maxi(1, int(round(u))),
		Color("#cfdcf0"))
	P.fill_ellipse(diff, cx, base_y - stem_h - bowl_h / 2, bowl_w, bowl_h / 2 + 1,
		Color(0.93, 0.87, 0.55, 0.92))
	P.fill_round_rect(diff, cx - bowl_w + 1, base_y - stem_h - bowl_h - 2, bowl_w * 2 - 2, 2,
		float(bowl_w), Color("#fff5c9"))
	P.fill_rect(spec, cx, base_y - stem_h - bowl_h, maxi(1, int(round(u))), stem_h + bowl_h,
		Color(0.95, 0.95, 0.95, 1.0))
	P.fill_circle(glow, cx, base_y - stem_h - bowl_h / 2, maxi(2, int(round(3.0 * u))),
		Color(1.0, 0.80, 0.36, 0.50))


# --- DJ booth ---------------------------------------------------------------

static func dj_textures(size_px: Vector2i) -> Dictionary:
	var s := maxi(64, size_px.x) * HD
	var w := s
	var h := maxi(64, size_px.y) * HD
	var u := float(w) / 128.0
	var diff := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var height := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var glow := Image.create(w, h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.4, 0.4, 0.4, 1.0))
	spec.fill(Color(0.28, 0.28, 0.28, 1.0))
	glow.fill(Color(0, 0, 0, 0))

	var cx := w * 0.5
	P.fill_soft_ellipse(diff, cx, float(h) * 0.56, 62.0 * u, 58.0 * u,
		Color(0.01, 0.0, 0.03, 0.52), 1.4)

	# Elevated stage deck.
	P.fill_round_rect(diff, int(round(2.0 * u)), int(round(4.0 * u)), w - int(round(4.0 * u)),
		h - int(round(8.0 * u)), 10.0 * u, Color("#0c0b1b"))
	P.stroke_round_rect(diff, int(round(2.0 * u)), int(round(4.0 * u)), w - int(round(4.0 * u)),
		h - int(round(8.0 * u)), 10.0 * u, maxf(1.5, 2.2 * u), Color("#7c5cff"))
	P.stroke_round_rect(spec, int(round(2.0 * u)), int(round(4.0 * u)), w - int(round(4.0 * u)),
		h - int(round(8.0 * u)), 10.0 * u, maxf(1.5, 2.2 * u), Color(0.90, 0.90, 0.90, 1.0))
	P.fill_round_rect(height, int(round(2.0 * u)), int(round(4.0 * u)), w - int(round(4.0 * u)),
		h - int(round(8.0 * u)), 10.0 * u, Color(0.62, 0.62, 0.62, 1.0))
	# Inner deck plate.
	P.fill_round_rect(diff, int(round(6.0 * u)), int(round(8.0 * u)), w - int(round(12.0 * u)),
		h - int(round(18.0 * u)), 8.0 * u, Color("#14112b"))
	# Corner deck bolts + edge tick marks.
	for bx in [int(round(6.5 * u)), w - int(round(6.5 * u))]:
		for by in [int(round(8.5 * u)), h - int(round(11.5 * u))]:
			P.fill_circle(diff, bx, by, maxi(1, int(round(1.8 * u))), Color("#b5893f"))
			P.fill_circle(spec, bx, by, maxi(1, int(round(1.8 * u))), Color(0.95, 0.95, 0.95, 1.0))

	# --- Flanking speaker towers ---------------------------------------------
	var tw := int(round(23.0 * u))
	var ty0 := int(round(14.0 * u))
	var th := h - int(round(28.0 * u))
	for side in 2:
		var sx := int(round(7.0 * u)) if side == 0 else w - int(round(7.0 * u)) - tw
		P.fill_round_rect(diff, sx, ty0, tw, th, 5.0 * u, Color("#07070f"))
		P.stroke_round_rect(diff, sx, ty0, tw, th, 5.0 * u, maxf(1.2, 1.8 * u), Color("#3b3566"))
		P.stroke_round_rect(spec, sx, ty0, tw, th, 5.0 * u, maxf(1.2, 1.8 * u), Color(0.8, 0.8, 0.8, 1.0))
		P.fill_round_rect(height, sx, ty0, tw, th, 5.0 * u, Color(0.82, 0.82, 0.82, 1.0))
		# Grille dots
		for gy in range(ty0 + int(round(6.0 * u)), ty0 + th - int(round(5.0 * u)), maxi(3, int(round(6.0 * u)))):
			for gx in range(sx + int(round(5.0 * u)), sx + tw - int(round(4.0 * u)), maxi(3, int(round(6.0 * u)))):
				P.fill_circle(diff, gx, gy, maxi(1, int(round(1.1 * u))), Color("#181731"))
		# Dual woofers
		var scx := sx + tw / 2
		var c1 := ty0 + int(round(float(th) * 0.36))
		var c2 := ty0 + int(round(float(th) * 0.74))
		for cc in [c1, c2]:
			var wr := int(round(8.6 * u))
			P.fill_circle(diff, scx, cc, wr, Color("#0b0a16"))
			P.stroke_circle(diff, scx, cc, wr, Color("#a78bfa"), maxf(1.6, 2.0 * u))
			P.stroke_circle(diff, scx, cc, int(round(wr * 0.66)), Color("#3d3470"), maxf(1.2, 1.4 * u))
			P.fill_circle(diff, scx, cc, int(round(wr * 0.50)), Color("#17132e"))
			P.fill_circle(diff, scx, cc, int(round(wr * 0.28)), Color("#22d3ee") if cc == c1 else Color("#f472b6"))
			var n := P.hash2(cc, side * 17 + 5)
			P.fill_circle(height, scx, cc, wr, Color(0.86 + n * 0.1, 0.86, 0.86, 1.0))
			P.fill_circle(spec, scx, cc, wr, Color(0.85, 0.85, 0.85, 1.0))
			P.stroke_circle(glow, scx, cc, wr, Color(0.62, 0.42, 1.0, 0.62), 2.4 * u)
			P.fill_soft_ellipse(glow, float(scx), float(cc), 10.0 * u, 10.0 * u,
				Color(0.55, 0.32, 1.0, 0.22), 1.8)
		# Tweeter
		var ty1 := ty0 + int(round(7.5 * u))
		P.fill_circle(diff, scx, ty1, int(round(3.2 * u)), Color("#0b0a16"))
		P.stroke_circle(diff, scx, ty1, int(round(3.2 * u)), Color("#67e8f9"), maxf(1.2, 1.4 * u))
		P.fill_circle(diff, scx, ty1, maxi(1, int(round(1.3 * u))), Color("#cffafe"))

	# --- Central DJ console --------------------------------------------------
	var dx := int(round(32.0 * u))
	var dw := w - dx * 2
	var dy := int(round(42.0 * u))
	var dh := int(round(66.0 * u))
	P.fill_round_rect(diff, dx, dy, dw, dh, 7.0 * u, Color("#171230"))
	P.stroke_round_rect(diff, dx, dy, dw, dh, 7.0 * u, maxf(1.6, 2.2 * u), Color("#5eead4"))
	P.stroke_round_rect(spec, dx, dy, dw, dh, 7.0 * u, maxf(1.6, 2.2 * u), Color(0.95, 0.95, 0.95, 1.0))
	P.fill_round_rect(height, dx, dy, dw, dh, 7.0 * u, Color(0.84, 0.84, 0.84, 1.0))
	# Console top bevel + LED strip
	P.fill_rect(diff, dx + int(round(5.0 * u)), dy + int(round(3.0 * u)),
		dw - int(round(10.0 * u)), maxi(1, int(round(1.6 * u))), Color("#4c3f96"))
	var lamp_cols := [Color("#22d3ee"), Color("#a78bfa"), Color("#fbbf24"), Color("#f472b6"), Color("#a3e635")]
	var lamp_span := float(dw - int(round(22.0 * u)))
	for i in 5:
		var lx := dx + int(round(11.0 * u)) + int(round(lamp_span * float(i) / 4.0))
		var ly := dy + int(round(7.8 * u))
		var lc: Color = lamp_cols[i]
		P.fill_circle(diff, lx, ly, maxi(1, int(round(1.9 * u))), lc.lightened(0.25))
		P.fill_circle(glow, lx, ly, maxi(2, int(round(3.2 * u))), Color(lc.r, lc.g, lc.b, 0.72))

	# Dual turntables.
	var tt_r := int(round(10.2 * u))
	var tt_y := dy + int(round(29.0 * u))
	for side in 2:
		var tcx := int(round(cx)) + (-int(round(13.5 * u)) if side == 0 else int(round(13.5 * u)))
		P.fill_circle(diff, tcx, tt_y, tt_r, Color("#06060e"))
		P.stroke_circle(diff, tcx, tt_y, tt_r, Color("#4b4a74"), maxf(1.2, 1.6 * u))
		for gr in [0.78, 0.56, 0.36]:
			P.stroke_circle(diff, tcx, tt_y, maxi(2, int(round(float(tt_r) * float(gr)))),
				Color("#1c1c33"), maxf(1.0, 1.0 * u))
		var label_col := Color("#22d3ee") if side == 0 else Color("#f472b6")
		P.fill_circle(diff, tcx, tt_y, int(round(3.4 * u)), label_col)
		P.fill_circle(diff, tcx, tt_y, maxi(1, int(round(1.2 * u))), Color("#f8fafc"))
		# Tonearm
		var arm_x0 := tcx + int(round(6.0 * u))
		var arm_y0 := tt_y - int(round(9.0 * u))
		var arm_x1 := tcx + int(round(1.5 * u))
		var arm_y1 := tt_y - int(round(2.0 * u))
		P.draw_line(diff, arm_x0, arm_y0, arm_x1, arm_y1, maxf(1.2, 1.5 * u), Color("#cbd5e1"))
		P.fill_circle(diff, arm_x0, arm_y0, maxi(1, int(round(2.0 * u))), Color("#f5d78a"))
		P.fill_circle(height, tcx, tt_y, tt_r, Color(0.88, 0.88, 0.88, 1.0))
		P.fill_circle(spec, tcx, tt_y, tt_r, Color(0.90, 0.90, 0.90, 1.0))
		P.stroke_circle(glow, tcx, tt_y, tt_r, Color(label_col.r, label_col.g, label_col.b, 0.55), 2.2 * u)
		P.fill_soft_ellipse(glow, float(tcx), float(tt_y), 10.0 * u, 10.0 * u,
			Color(label_col.r, label_col.g, label_col.b, 0.20), 1.8)

	# Centre mixer with faders and LED meters.
	var mx := int(round(cx)) - int(round(5.5 * u))
	var my := dy + int(round(17.0 * u))
	var mw := int(round(11.0 * u))
	var mh := int(round(42.0 * u))
	P.fill_round_rect(diff, mx, my, mw, mh, 3.0 * u, Color("#0a0916"))
	P.stroke_round_rect(diff, mx, my, mw, mh, 3.0 * u, maxf(1.0, 1.3 * u), Color("#39406b"))
	P.fill_round_rect(height, mx, my, mw, mh, 3.0 * u, Color(0.84, 0.84, 0.84, 1.0))
	var fader_cols := [Color("#a3e635"), Color("#fbbf24"), Color("#22d3ee")]
	for i in 3:
		var fx := mx + int(round(float(mw) * (float(i + 1) / 4.0)))
		P.fill_rect(diff, fx, my + int(round(4.0 * u)), maxi(2, int(round(1.6 * u))),
			mh - int(round(8.0 * u)), Color("#202747"))
		var knob_y := my + int(round(float(mh) * (0.30 + 0.18 * float(i))))
		var fc: Color = fader_cols[i]
		P.fill_rect(diff, fx - int(round(1.5 * u)), knob_y, maxi(3, int(round(4.6 * u))),
			maxi(2, int(round(2.4 * u))), fc.lightened(0.2))
		P.fill_rect(glow, fx - int(round(1.5 * u)), knob_y - int(round(1.0 * u)),
			maxi(3, int(round(4.6 * u))), maxi(3, int(round(4.4 * u))),
			Color(fc.r, fc.g, fc.b, 0.78))
	# Tiny level LEDs above the mixer
	for i in 4:
		var ex := mx + int(round(1.0 * u)) + i * int(round(2.6 * u))
		var ec: Color = [Color("#a3e635"), Color("#fbbf24"), Color("#f472b6"), Color("#22d3ee")][i]
		P.fill_rect(diff, ex, my - int(round(4.5 * u)), maxi(1, int(round(1.6 * u))),
			maxi(1, int(round(2.0 * u))), ec)
		P.fill_rect(glow, ex - 1, my - int(round(5.5 * u)), maxi(2, int(round(3.0 * u))),
			maxi(3, int(round(3.6 * u))), Color(ec.r, ec.g, ec.b, 0.80))

	# Front truss rail with violet LED underglow.
	var rail_y := h - int(round(19.0 * u))
	var rx0 := int(round(12.0 * u))
	var rw := w - int(round(24.0 * u))
	P.fill_round_rect(diff, rx0, rail_y, rw, int(round(6.0 * u)), 3.0 * u, Color("#100e22"))
	P.fill_rect(diff, rx0 + int(round(4.0 * u)), rail_y + int(round(2.0 * u)),
		rw - int(round(8.0 * u)), maxi(1, int(round(1.8 * u))), Color("#c4b5fd"))
	P.fill_rect(glow, rx0 + int(round(2.0 * u)), rail_y + int(round(0.5 * u)),
		rw - int(round(4.0 * u)), maxi(3, int(round(5.0 * u))), Color(0.66, 0.42, 1.0, 0.92))
	P.fill_soft_ellipse(glow, cx, float(rail_y + 4), 56.0 * u, 12.0 * u, Color(0.58, 0.34, 1.0, 0.25), 1.8)
	# Small gold brackets on rail ends.
	for ex in [rx0, rx0 + rw - int(round(4.0 * u))]:
		P.fill_rect(diff, ex, rail_y, maxi(2, int(round(4.0 * u))), int(round(6.0 * u)), Color("#e0b45c"))
		P.fill_rect(spec, ex, rail_y, maxi(2, int(round(4.0 * u))), int(round(6.0 * u)), Color(0.95, 0.95, 0.95, 1.0))

	return {
		"canvas": P.build_canvas_texture(diff, height, spec, 2.4, Color(0.90, 0.88, 1.0), 0.74),
		"glow": ImageTexture.create_from_image(glow),
	}


# --- Entrance runner --------------------------------------------------------

static func entrance_textures(size_px: Vector2i) -> Dictionary:
	# The runner is two cells wide and one cell tall (world); drawn at HD 2x.
	var w := maxi(64, size_px.x * 2) * HD
	var h := maxi(32, size_px.y) * HD
	var u := float(h) / 64.0
	var diff := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var height := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var glow := Image.create(w, h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.4, 0.4, 0.4, 1.0))
	spec.fill(Color(0.3, 0.3, 0.3, 1.0))
	glow.fill(Color(0, 0, 0, 0))

	var cx := int(w / 2)
	var runner_w := int(round(float(w) * 0.48))
	var rx0 := cx - runner_w / 2
	var border := maxi(2, int(round(3.0 * u)))

	# Contact shadow under the runner and posts.
	P.fill_soft_ellipse(diff, float(cx), float(h) * 0.58, float(runner_w) * 0.62, float(h) * 0.52,
		Color(0.01, 0.0, 0.03, 0.5), 1.4)

	# Velvet runner.
	for y in h:
		for x in range(rx0, rx0 + runner_w):
			var tx := float(x - rx0) / float(maxi(1, runner_w - 1))
			var ty := float(y) / float(maxi(1, h - 1))
			var edge := minf(tx, 1.0 - tx)
			var is_border := edge < float(border) / float(mini(1000, runner_w))
			var n := P.hash2(x * 5 + 17, y * 3 + 29)
			var c: Color
			var hv: float
			var sp: float
			if is_border:
				var hi := edge > float(border - 2) / float(runner_w)
				c = Color("#f6d27e") if hi else Color("#c7963e")
				c = c.darkened((n - 0.5) * 0.10)
				hv = 0.86
				sp = 0.90
			else:
				var center_lit := 1.0 - absf(tx - 0.5) * 1.25
				c = Color("#54102f").lerp(Color("#8d1949"), clampf(center_lit, 0.0, 1.0) * 0.75)
				c = c.lightened((n - 0.5) * 0.08)
				if (x + y) % 2 == 0:
					c = c.darkened(0.055)
				# Gold art-deco chevrons pointing into the club (up).
				var cy := float(y) / float(h)
				var chevron := absf(absf(tx - 0.5) - (cy * 0.62 + 0.08))
				var chevron2 := absf(absf(tx - 0.5) - (cy * 0.62 - 0.32))
				if chevron < 0.035 or chevron2 < 0.035:
					c = c.lerp(Color("#e3b45d"), 0.62)
				hv = 0.46 + (0.10 if chevron < 0.035 else 0.0)
				sp = 0.20
			diff.set_pixel(x, y, c)
			height.set_pixel(x, y, Color(hv, hv, hv, 1.0))
			spec.set_pixel(x, y, Color(sp, sp, sp, 1.0))

	# Threshold mint LED strip at the doorway lip.
	var strip_y := h - int(round(6.0 * u))
	var strip_h := maxi(2, int(round(2.4 * u)))
	P.fill_round_rect(diff, rx0 + border + 2, strip_y, runner_w - border * 2 - 4, strip_h,
		1.0, Color("#8bf7b0"))
	P.fill_rect(glow, rx0 + border, strip_y - 2, runner_w - border * 2, strip_h + 5,
		Color(0.29, 0.92, 0.55, 0.95))
	P.fill_soft_ellipse(glow, float(cx), float(strip_y + 2), float(runner_w) * 0.62, 10.0 * u,
		Color(0.25, 0.85, 0.52, 0.30), 1.8)
	P.fill_soft_ellipse(glow, float(cx), float(h) * 0.42, float(runner_w) * 0.36, float(h) * 0.34,
		Color(1.0, 0.35, 0.52, 0.18), 1.7)
	P.fill_soft_ellipse(glow, float(cx), float(h) * 0.42, float(runner_w) * 0.32, float(h) * 0.28,
		Color(1.0, 0.78, 0.35, 0.18), 1.8)

	# Gold stanchion posts with warm mint lamps.
	var post_y := int(round(float(h) * 0.48))
	var post_r := maxi(2, int(round(3.2 * u)))
	for px in [rx0 - int(round(9.0 * u)), rx0 + runner_w + int(round(9.0 * u))]:
		P.fill_ellipse(diff, px, post_y + int(round(12.0 * u)), int(round(5.5 * u)), int(round(2.2 * u)),
			Color(0.02, 0.0, 0.04, 0.5))
		P.fill_rect(diff, px - maxi(1, int(round(1.3 * u))), post_y - int(round(6.0 * u)),
			maxi(2, int(round(2.6 * u))), int(round(18.0 * u)), Color("#b58a3e"))
		P.fill_rect(diff, px - maxi(1, int(round(1.3 * u))), post_y - int(round(6.0 * u)),
			maxi(1, int(round(1.0 * u))), int(round(18.0 * u)), Color("#ffe19a"))
		P.fill_ellipse(diff, px, post_y + int(round(12.0 * u)), int(round(4.5 * u)), int(round(1.8 * u)),
			Color("#c79a48"))
		P.fill_circle(diff, px, post_y - int(round(8.0 * u)), post_r, Color("#ffe8a8"))
		P.fill_circle(diff, px, post_y - int(round(8.0 * u)), maxi(1, post_r - 1), Color("#fff6d8"))
		P.fill_circle(spec, px, post_y - int(round(8.0 * u)), post_r, Color(0.95, 0.95, 0.95, 1.0))
		P.fill_soft_ellipse(glow, float(px), float(post_y - int(round(8.0 * u))),
			9.0 * u, 9.0 * u, Color(1.0, 0.84, 0.42, 0.62), 1.8)
		# Mint accent cap on the post
		P.fill_rect(diff, px - maxi(1, int(round(1.3 * u))), post_y + int(round(4.0 * u)),
			maxi(2, int(round(2.6 * u))), maxi(1, int(round(1.6 * u))), Color("#5eead4"))
		P.fill_rect(glow, px - maxi(1, int(round(2.0 * u))), post_y + int(round(3.5 * u)),
			maxi(3, int(round(4.0 * u))), maxi(2, int(round(3.2 * u))), Color(0.35, 0.92, 0.82, 0.75))

	return {
		"canvas": P.build_canvas_texture(diff, height, spec, 2.2, Color(0.92, 0.90, 1.0), 0.72),
		"glow": ImageTexture.create_from_image(glow),
	}


# --- END FURNITURE ---
