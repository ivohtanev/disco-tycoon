extends RefCounted

## HD procedural floor, carpet and wall tile art for the club venue.
## The tileset is authored at HD times the tile cell size and rendered with a
## TileMapLayer scale of 1 / HD so every cell gets twice the texel density.

const P = preload("res://scripts/ui/visuals/ClubPaint.gd")
const HD := 2


# --- Seamless HD obsidian floor ---------------------------------------------

static func floor_surface_texture(tile_px: int = 256) -> CanvasTexture:
	var diff := Image.create(tile_px, tile_px, false, Image.FORMAT_RGBA8)
	var height := Image.create(tile_px, tile_px, false, Image.FORMAT_RGBA8)
	var spec := Image.create(tile_px, tile_px, false, Image.FORMAT_RGBA8)
	var base_dark := Color("#060912")
	var base_mid := Color("#0c1323")
	var vein_col := Color("#23365c")
	var fleck_col := Color("#8ea9dc")

	for y in tile_px:
		var v := float(y) / float(tile_px)
		for x in tile_px:
			var u := float(x) / float(tile_px)
			var n_low := P.tile_noise(u, v, 3, 11)
			var n_mid := P.tile_noise(u, v, 7, 23)
			var n_fine := P.tile_noise(u, v, 28, 41)
			var hash := P.hash2(x * 7 + 13, y * 11 + 29)
			var warp_a := P.tile_noise(u + 0.37, v + 0.61, 4, 59) - 0.5
			var warp_b := P.tile_noise(u + 0.73, v + 0.19, 4, 67) - 0.5

			var cloud := clampf(n_low * 0.52 + n_mid * 0.33 + n_fine * 0.15, 0.0, 1.0)
			var c := base_dark.lerp(base_mid, smoothstep(0.28, 0.78, cloud))

			# Subtle mineral veins create depth without turning the floor gray.
			var phase_a := (u * 2.0 + v * 3.0 + warp_a * 0.95 + warp_b * 0.35) * TAU
			var vein_a := pow(1.0 - absf(sin(phase_a)), 20.0)
			var phase_b := (u * 3.0 - v * 1.0 + warp_b * 0.8 - warp_a * 0.3) * TAU
			var vein_b := pow(1.0 - absf(sin(phase_b)), 26.0)
			var vein := clampf(vein_a * 0.62 + vein_b * 0.38, 0.0, 1.0)
			c = c.lerp(vein_col, vein * (0.20 + 0.16 * n_mid))

			# Micro grain + sparse mica flecks keep the surface tactile up close.
			var grain := (hash - 0.5) * 0.045 + (n_fine - 0.5) * 0.035
			c = Color(clampf(c.r + grain, 0.0, 1.0), clampf(c.g + grain, 0.0, 1.0),
				clampf(c.b + grain * 1.15, 0.0, 1.0), 1.0)
			var fleck := 0.0
			if hash > 0.9965:
				fleck = (hash - 0.9965) / 0.0035
				c = c.lerp(fleck_col, 0.38 + 0.35 * fleck)
			elif n_fine > 0.87:
				c = c.lerp(vein_col, (n_fine - 0.87) * 0.7)

			diff.set_pixel(x, y, c)
			var h_val := clampf(0.5 + (n_fine - 0.5) * 0.22 + (n_mid - 0.5) * 0.08 - vein * 0.05, 0.0, 1.0)
			height.set_pixel(x, y, Color(h_val, h_val, h_val, 1.0))
			var sp := clampf(0.68 + (n_mid - 0.5) * 0.18 + vein * 0.14 + fleck * 0.25, 0.0, 1.0)
			spec.set_pixel(x, y, Color(sp, sp, sp, 1.0))

	return P.build_canvas_texture(diff, height, spec, 1.25, Color(0.74, 0.84, 1.0), 0.74)


# --- HD tile atlas -----------------------------------------------------------

static func floor_tileset(cell_px: int = 32) -> TileSet:
	var tile_px := cell_px * HD
	var cols := 4
	var rows := 4
	var atlas_w := cols * tile_px
	var atlas_h := rows * tile_px
	var diff := Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	var height := Image.create(atlas_h, atlas_h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.45, 0.45, 0.45, 1.0))
	spec.fill(Color(0.35, 0.35, 0.35, 1.0))

	# Row 0: four obsidian floor tile variants (fallback cells).
	for v in 4:
		_paint_obsidian_tile(diff, height, spec, v * tile_px, 0, tile_px, v)
	# Row 1: VIP carpets, dancefloor base, entrance runner mat.
	_paint_vip_carpet(diff, height, spec, 0, tile_px, tile_px, 0)
	_paint_vip_carpet(diff, height, spec, tile_px, tile_px, tile_px, 1)
	_paint_dancefloor_base(diff, height, spec, 2 * tile_px, tile_px, tile_px)
	_paint_entrance_mat(diff, height, spec, 3 * tile_px, tile_px, tile_px)
	# Row 2: horizontal wall, vertical wall, corner pillar, decorated wall.
	_paint_wall_tile(diff, height, spec, 0, 2 * tile_px, tile_px, false, false)
	_paint_wall_tile(diff, height, spec, tile_px, 2 * tile_px, tile_px, true, false)
	_paint_pillar_tile(diff, height, spec, 2 * tile_px, 2 * tile_px, tile_px)
	_paint_wall_tile(diff, height, spec, 3 * tile_px, 2 * tile_px, tile_px, false, true)
	# Row 3: decorated vertical wall.
	_paint_wall_tile(diff, height, spec, 0, 3 * tile_px, tile_px, true, true)

	var canvas_tex := P.build_canvas_texture(diff, height, spec, 2.1, Color(0.80, 0.86, 1.0), 0.74)
	var tileset := TileSet.new()
	tileset.tile_size = Vector2i(tile_px, tile_px)
	var source := TileSetAtlasSource.new()
	source.texture = canvas_tex
	source.texture_region_size = Vector2i(tile_px, tile_px)
	for y in rows:
		for x in cols:
			if y == 3 and x > 0:
				continue
			source.create_tile(Vector2i(x, y))
	tileset.add_source(source, 0)
	return tileset


# --- Tile painters -----------------------------------------------------------

static func _paint_obsidian_tile(diff: Image, height: Image, spec: Image,
		ox: int, oy: int, s: int, variant: int) -> void:
	# Seamless HD polished obsidian. Cloud, warp and vein layers use integer
	# periods so they flow across adjacent tiles without visible seams; the
	# variant only adds sparse grain/fleck variation on top.
	var base_dark := Color("#070c17")
	var base_mid := Color("#0f172c")
	var vein_col := Color("#284273")
	var fleck_col := Color("#a8c2f0")
	var seed := 23
	var shade: float = [1.0, 0.97, 1.02, 0.99][variant % 4]
	for y in s:
		var v := float(y) / float(s)
		for x in s:
			var u := float(x) / float(s)
			var n_low := P.tile_noise(u, v, 2, seed)
			var n_mid := P.tile_noise(u, v, 4, seed + 3)
			var n_fine := P.tile_noise(u, v, 16, seed + 7)
			var hash := P.hash2(x * 7 + variant * 31 + 13, y * 11 + variant * 23 + 29)
			var warp_a := P.tile_noise(u + 0.37, v + 0.61, 2, seed + 9) - 0.5
			var warp_b := P.tile_noise(u + 0.73, v + 0.19, 2, seed + 13) - 0.5
			var cloud := clampf(n_low * 0.50 + n_mid * 0.38 + n_fine * 0.12, 0.0, 1.0)
			var c := base_dark.lerp(base_mid, smoothstep(0.26, 0.84, cloud))
			var phase_a := (u + v * 2.0 + warp_a * 0.95 + warp_b * 0.35) * TAU
			var vein_a := pow(1.0 - absf(sin(phase_a)), 26.0)
			var phase_b := (u * 2.0 - v + warp_b * 0.85 - warp_a * 0.30) * TAU
			var vein_b := pow(1.0 - absf(sin(phase_b)), 30.0)
			var vein := clampf(vein_a * 0.60 + vein_b * 0.40, 0.0, 1.0)
			c = c.lerp(vein_col, vein * (0.16 + 0.12 * n_mid))
			var grain := (hash - 0.5) * 0.022 + (n_fine - 0.5) * 0.02
			c = Color(clampf(c.r * shade + grain, 0.0, 1.0), clampf(c.g * shade + grain, 0.0, 1.0),
				clampf(c.b * shade + grain * 1.15, 0.0, 1.0), 1.0)
			var fleck := 0.0
			if hash > 0.9986:
				fleck = (hash - 0.9986) / 0.0014
				c = c.lerp(fleck_col, 0.20 + 0.26 * fleck)
			elif n_fine > 0.90:
				c = c.lerp(vein_col, (n_fine - 0.90) * 0.65)
			diff.set_pixel(ox + x, oy + y, c)
			var h := clampf(0.50 + (n_fine - 0.5) * 0.12 + (n_mid - 0.5) * 0.07 - vein * 0.05, 0.0, 1.0)
			height.set_pixel(ox + x, oy + y, Color(h, h, h, 1.0))
			var sp := clampf(0.62 + (n_mid - 0.5) * 0.18 + vein * 0.16 + fleck * 0.24, 0.0, 1.0)
			spec.set_pixel(ox + x, oy + y, Color(sp, sp, sp, 1.0))


static func _paint_vip_carpet(diff: Image, height: Image, spec: Image,
		ox: int, oy: int, s: int, variant: int) -> void:
	var cell := maxi(8, s / 4)
	var base_a := Color("#220b2a") if variant == 0 else Color("#290d2e")
	var base_b := Color("#311139") if variant == 0 else Color("#3a123c")
	var line_variant := Color("#5b1955") if variant == 0 else Color("#6b1b58")
	var line_alt := Color("#431347")
	for y in s:
		for x in s:
			var weave := ((x + y) % 2 == 0)
			var n := P.hash2(x + variant * 43, y + variant * 29)
			var band := 0.5 + 0.5 * sin(float(x + y) / float(s) * 6.0 * PI)
			var c := base_a.lerp(base_b, clampf(band * 0.6 + n * 0.4, 0.0, 1.0))
			if not weave:
				c = c.darkened(0.055)
			# Art-deco diamond lattice, kept subtle so guests stay readable.
			var d1 := posmod(x + y, cell)
			var d2 := posmod(x - y + cell * 8, cell)
			var line := 0
			var two := maxi(1, s / 32)
			if d1 < two or d2 < two:
				line = 1
				c = c.lerp(line_variant, 0.62)
			elif d1 < two * 2 or d2 < two * 2:
				line = 1
				c = c.lerp(line_alt, 0.34)
			# Tiny brass intersections where the lattice crosses.
			if (x + y) % cell == 0 and (x - y + cell * 8) % cell == 0:
				c = c.lerp(Color("#c69a4a"), 0.62)
			diff.set_pixel(ox + x, oy + y, c)
			var h := 0.46 + (0.13 if line == 1 else 0.0) + (n - 0.5) * 0.07
			height.set_pixel(ox + x, oy + y, Color(h, h, h, 1.0))
			var sp := (0.30 if line == 1 else 0.18) + (n - 0.5) * 0.05
			spec.set_pixel(ox + x, oy + y, Color(sp, sp, sp, 1.0))


static func _paint_dancefloor_base(diff: Image, height: Image, spec: Image,
		ox: int, oy: int, s: int) -> void:
	var seam := maxi(2, s / 20)
	for y in s:
		for x in s:
			var edge := (x < seam or y < seam or x >= s - seam or y >= s - seam)
			var n := P.hash2(x * 3 + 5, y * 7 + 11)
			var c := Color("#04060c")
			var h := 0.22
			var sp := 0.35
			if not edge:
				var sheen := 0.5 + 0.5 * sin((float(x) + float(y)) / float(s) * PI)
				c = Color("#0b1120").lerp(Color("#17223c"), sheen * 0.55 + n * 0.2)
				h = 0.6 + (n - 0.5) * 0.08
				sp = 0.78
				var bevel := maxi(1, s / 32)
				if x < seam + bevel or y < seam + bevel or x >= s - seam - bevel or y >= s - seam - bevel:
					c = c.lerp(Color("#324a72"), 0.55)
			diff.set_pixel(ox + x, oy + y, c)
			height.set_pixel(ox + x, oy + y, Color(h, h, h, 1.0))
			spec.set_pixel(ox + x, oy + y, Color(sp, sp, sp, 1.0))
	# Corner rivet lights
	var rivet := maxi(2, s / 24)
	for cx in [seam + rivet, s - seam - rivet]:
		for cy in [seam + rivet, s - seam - rivet]:
			P.fill_circle(diff, ox + cx, oy + cy, rivet, Color("#67e8f9"))
			P.fill_circle(diff, ox + cx, oy + cy, maxi(1, rivet - 1), Color("#e0fbff"))


static func _paint_entrance_mat(diff: Image, height: Image, spec: Image,
		ox: int, oy: int, s: int) -> void:
	var border := maxi(3, int(round(float(s) * 0.11)))
	for y in s:
		for x in s:
			var n := P.hash2(x * 5 + 3, y * 3 + 17)
			var is_border := x < border or x >= s - border
			var c := Color("#6a1533").lerp(Color("#941d46"), 0.5 + 0.5 * sin(float(x) / float(s) * PI))
			var h := 0.48
			var sp := 0.26
			if is_border:
				var hi := (x == border - 1 or x == s - border)
				c = Color("#f0c66b") if hi else Color("#b7863b")
				c = c.darkened((n - 0.5) * 0.12)
				h = 0.85
				sp = 0.88
			else:
				c = c.darkened((n - 0.5) * 0.16)
				var weave := ((x + y) % 2 == 0)
				if not weave:
					c = c.darkened(0.06)
				# Subtle central art-deco chevron in the velvet.
				var chev := absf(fposmod(float(y) / float(s) * 4.0, 1.0) - 0.5)
				var center := absf(float(x) / float(s) - 0.5)
				if absf(center - chev * 0.28) < 0.018:
					c = c.lerp(Color("#d38b3f"), 0.4)
			diff.set_pixel(ox + x, oy + y, c)
			height.set_pixel(ox + x, oy + y, Color(h, h, h, 1.0))
			spec.set_pixel(ox + x, oy + y, Color(sp, sp, sp, 1.0))


static func _paint_wall_tile(diff: Image, height: Image, spec: Image,
		ox: int, oy: int, s: int, vertical: bool, decorated: bool) -> void:
	var axis_a := 0.10
	var axis_b := 0.90
	var p1 := maxi(1, int(round(float(s) / 48.0)))
	var p2 := maxi(2, int(round(float(s) / 24.0)))
	for y in s:
		var v := float(y) / float(s)
		for x in s:
			var u := float(x) / float(s)
			var across := v if vertical else u
			var along := u if vertical else v
			var n := P.hash2(x * 7 + (911 if vertical else 17), y * 11 + (73 if decorated else 131))
			var c: Color
			var h: float
			var sp: float

			# Moldings sit on the two sides perpendicular to the wall run.
			var edge := across
			if edge < axis_a or edge > axis_b:
				c = Color("#0b0917")
				h = 0.42
				sp = 0.36
				var stripe := false
				if (edge >= 0.062 and edge <= 0.088) or (edge >= 0.912 and edge <= 0.938):
					stripe = true
				if stripe:
					c = Color("#d3a552").lerp(Color("#ffe19a"), clampf(0.35 + 0.65 * sin(along * PI), 0.0, 1.0))
					h = 0.92
					sp = 0.95
				elif edge >= 0.03 and edge <= 0.042:
					c = Color("#231735")
					h = 0.62
					sp = 0.42
				elif edge >= 0.10 and edge <= 0.112 or edge >= 0.888 and edge <= 0.90:
					c = Color("#05040c")
					h = 0.18
					sp = 0.16
			else:
				# Two fluted velvet cushions per tile with a seamed centre.
				var flute_t := along * 2.0 - 0.5
				var ridge := 0.5 + 0.5 * cos(flute_t * TAU)
				var ridge_p := pow(ridge, 1.35)
				var low := Color("#160f29")
				var mid := Color("#281b46")
				var high := Color("#4a3578")
				c = low.lerp(mid, ridge_p)
				c = c.lerp(high, pow(ridge, 3.0) * 0.55)
				# Vertical (along the cloth) light falloff + woven grain.
				var fold := 0.78 + 0.22 * sin(along * PI * 2.0 + 0.5)
				c = c.darkened(1.0 - fold)
				c = c.lightened((n - 0.5) * 0.09)
				h = 0.38 + ridge_p * 0.28 + (n - 0.5) * 0.04
				sp = 0.16 + ridge_p * 0.14
				# Dark seam where the velvet meets the next flute.
				if ridge < 0.055:
					c = c.darkened(0.45)
					h = 0.2
					sp = 0.12
			diff.set_pixel(ox + x, oy + y, c)
			height.set_pixel(ox + x, oy + y, Color(h, h, h, 1.0))
			spec.set_pixel(ox + x, oy + y, Color(sp, sp, sp, 1.0))

	# Top and bottom / side gold nail-head trims along the moldings.
	if not vertical:
		for x in range(p2, s - p2, 8 * p1):
			for yy in [int(float(s) * 0.158), int(float(s) * 0.842)]:
				P.fill_circle(diff, ox + x, oy + yy, p1, Color("#f1cb77"))
				P.fill_circle(spec, ox + x, oy + yy, p1 + 1, Color(0.92, 0.92, 0.92, 1.0))
	else:
		for y in range(p2, s - p2, 8 * p1):
			for xx in [int(float(s) * 0.158), int(float(s) * 0.842)]:
				P.fill_circle(diff, ox + xx, oy + y, p1, Color("#f1cb77"))
				P.fill_circle(spec, ox + xx, oy + y, p1 + 1, Color(0.92, 0.92, 0.92, 1.0))

	if decorated:
		var cx := float(ox) + float(s) * 0.5
		var cy := float(oy) + float(s) * 0.5
		var r := float(s) * 0.22
		var points := [
			Vector2(cx, cy - r), Vector2(cx + r * 0.92, cy),
			Vector2(cx, cy + r), Vector2(cx - r * 0.92, cy),
		]
		for i in 4:
			var a: Vector2 = points[i]
			var b: Vector2 = points[(i + 1) % 4]
			P.draw_line(diff, int(a.x), int(a.y), int(b.x), int(b.y), float(p2), Color("#c99c4a"))
			P.draw_line(spec, int(a.x), int(a.y), int(b.x), int(b.y), float(p2), Color(0.95, 0.95, 0.95, 1.0))
			P.draw_line(height, int(a.x), int(a.y), int(b.x), int(b.y), float(p2), Color(0.95, 0.95, 0.95, 1.0))
		P.fill_circle(diff, int(cx), int(cy), maxi(2, int(r * 0.48)), Color("#0b0917"))
		P.fill_circle(diff, int(cx), int(cy), maxi(1, int(r * 0.22)), Color("#ffd76a"))
		P.fill_circle(spec, int(cx), int(cy), maxi(2, int(r * 0.48)), Color(0.95, 0.95, 0.95, 1.0))


static func _paint_pillar_tile(diff: Image, height: Image, spec: Image,
		ox: int, oy: int, s: int) -> void:
	var m := maxi(2, s / 20)
	for y in s:
		for x in s:
			var n := P.hash2(x * 11 + 5, y * 13 + 7)
			var c := Color("#0b0917").lerp(Color("#1a1230"), (n - 0.5) * 0.2 + 0.5)
			var h := 0.42
			var sp := 0.38
			if x < m or y < m or x >= s - m or y >= s - m:
				c = Color("#05040b")
				h = 0.25
				sp = 0.2
			diff.set_pixel(ox + x, oy + y, c)
			height.set_pixel(ox + x, oy + y, Color(h, h, h, 1.0))
			spec.set_pixel(ox + x, oy + y, Color(sp, sp, sp, 1.0))
	var inset := maxi(3, int(round(float(s) * 0.14)))
	P.fill_round_rect(diff, ox + inset, oy + inset, s - inset * 2, s - inset * 2,
		float(s) * 0.13, Color("#1b1332"))
	P.stroke_round_rect(diff, ox + inset, oy + inset, s - inset * 2, s - inset * 2,
		float(s) * 0.13, maxf(1.5, float(s) / 28.0), Color("#c79b4b"))
	P.stroke_round_rect(spec, ox + inset, oy + inset, s - inset * 2, s - inset * 2,
		float(s) * 0.13, maxf(1.5, float(s) / 24.0), Color(0.95, 0.95, 0.95, 1.0))
	P.stroke_round_rect(height, ox + inset, oy + inset, s - inset * 2, s - inset * 2,
		float(s) * 0.13, maxf(1.5, float(s) / 24.0), Color(0.95, 0.95, 0.95, 1.0))
	# Glowing gem inlay
	var cx := ox + s / 2
	var cy := oy + s / 2
	var gem := maxi(3, s / 11)
	P.fill_circle(diff, cx, cy, gem, Color("#0a0715"))
	P.stroke_circle(diff, cx, cy, gem, Color("#e0b45e"), maxf(1.5, float(s) / 32.0))
	P.fill_circle(diff, cx, cy, maxi(1, gem - 2), Color("#ff5ea8"))
	P.fill_circle(diff, cx - maxi(1, gem / 3), cy - maxi(1, gem / 3), maxi(1, gem / 3), Color("#ffe3f2"))
	P.fill_circle(spec, cx, cy, gem, Color(0.95, 0.95, 0.95, 1.0))
