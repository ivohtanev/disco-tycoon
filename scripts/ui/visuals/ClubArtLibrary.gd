class_name ClubArtLibrary
extends RefCounted

## Procedural pixel-art and normal-map texture factory for Nightclub Tycoon.
## Generates crisp CanvasTextures (diffuse + normal + specular) so Godot's
## PointLight2D and TileMapLayer render rich, tactile 2D club surfaces and
## stylized characters instead of flat primitive outlines.

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


static func floor_tileset(cell_px: int = 32) -> TileSet:
	var key := "tileset_%d" % cell_px
	if _cache.has(key):
		return _cache[key]

	var cols := 4
	var rows := 3
	var atlas_w := cols * cell_px
	var atlas_h := rows * cell_px
	var diff := Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	var height := Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.5, 0.5, 0.5, 1.0))
	spec.fill(Color(0.25, 0.25, 0.25, 1.0))

	# Row 0: 4 dark slate/obsidian club floor tile variants
	for v in 4:
		_paint_slate_tile(diff, height, spec, v * cell_px, 0, cell_px, v)

	# Row 1: lounge carpet (0,1), (1,1), dancefloor base (2,1), entrance mat (3,1)
	_paint_carpet_tile(diff, height, spec, 0, cell_px, cell_px, 0)
	_paint_carpet_tile(diff, height, spec, cell_px, cell_px, cell_px, 1)
	_paint_dancefloor_base_tile(diff, height, spec, 2 * cell_px, cell_px, cell_px)
	_paint_entrance_tile(diff, height, spec, 3 * cell_px, cell_px, cell_px)

	# Row 2: perimeter brick wall (0,2), acoustic panel wall (1,2), corner pillar (2,2)
	_paint_wall_tile(diff, height, spec, 0, 2 * cell_px, cell_px, 0)
	_paint_wall_tile(diff, height, spec, cell_px, 2 * cell_px, cell_px, 1)
	_paint_pillar_tile(diff, height, spec, 2 * cell_px, 2 * cell_px, cell_px)

	var canvas_tex := _build_canvas_texture(diff, height, spec, 2.4)
	var tileset := TileSet.new()
	tileset.tile_size = Vector2i(cell_px, cell_px)
	var source := TileSetAtlasSource.new()
	source.texture = canvas_tex
	source.texture_region_size = Vector2i(cell_px, cell_px)
	for y in rows:
		for x in cols:
			if y == 2 and x == 3:
				continue
			source.create_tile(Vector2i(x, y))
	tileset.add_source(source, 0)
	_cache[key] = tileset
	return tileset


static func bar_textures(size_px: Vector2i) -> Dictionary:
	var key := "bar_%dx%d" % [size_px.x, size_px.y]
	if _cache.has(key):
		return _cache[key]
	var w := maxi(64, size_px.x)
	var h := maxi(32, size_px.y)
	var diff := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var height := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var glow := Image.create(w, h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.3, 0.3, 0.3, 1.0))
	spec.fill(Color(0.2, 0.2, 0.2, 1.0))
	glow.fill(Color(0, 0, 0, 0))

	# Outer dark wood/metal base frame
	_fill_rect(diff, 2, 2, w - 4, h - 4, Color("#15192a"))
	_fill_rect(height, 2, 2, w - 4, h - 4, Color(0.55, 0.55, 0.55, 1.0))
	_stroke_rect(diff, 2, 2, w - 4, h - 4, Color("#2a3556"))

	# Back-bar bottle shelf (upper zone)
	var shelf_h := maxi(14, int(h * 0.34))
	_fill_rect(diff, 6, 5, w - 12, shelf_h, Color("#0b0e1a"))
	_fill_rect(height, 6, 5, w - 12, shelf_h, Color(0.42, 0.42, 0.42, 1.0))
	_fill_rect(glow, 8, 6, w - 16, 2, Color(0.16, 0.85, 0.96, 0.75))

	var bottle_colors := [
		Color("#22d3ee"), Color("#f472b6"), Color("#facc15"),
		Color("#a3e635"), Color("#38bdf8"), Color("#fb7185"),
		Color("#c084fc"), Color("#34d399"),
	]
	var bottle_count := maxi(6, (w - 20) / 11)
	for i in bottle_count:
		var bx := 11 + int(float(i) * float(w - 26) / float(maxi(1, bottle_count - 1)))
		var bh := 7 + (i * 3) % 4
		var by := 6 + shelf_h - bh - 2
		var bcol: Color = bottle_colors[i % bottle_colors.size()]
		_fill_rect(diff, bx - 2, by, 5, bh, bcol.darkened(0.25))
		_fill_rect(diff, bx - 1, by - 2, 3, 2, Color("#e2e8f0"))
		_fill_rect(height, bx - 2, by, 5, bh, Color(0.78, 0.78, 0.78, 1.0))
		_fill_rect(spec, bx - 2, by, 5, bh, Color(0.95, 0.95, 0.95, 1.0))
		_fill_rect(glow, bx - 1, by + 1, 3, bh - 2, Color(bcol.r, bcol.g, bcol.b, 0.85))

	# Bartender walkway behind counter
	var counter_y := int(h * 0.52)
	_fill_rect(diff, 6, 5 + shelf_h, w - 12, counter_y - (5 + shelf_h), Color("#101424"))

	# Polished dark marble/mahogany main bar counter
	var counter_h := maxi(10, int(h * 0.28))
	_fill_rect(diff, 4, counter_y, w - 8, counter_h, Color("#241b2f"))
	_fill_rect(diff, 4, counter_y, w - 8, 3, Color("#49385f"))
	_fill_rect(diff, 6, counter_y + 3, w - 12, counter_h - 6, Color("#1a1526"))
	_fill_rect(height, 4, counter_y, w - 8, counter_h, Color(0.88, 0.88, 0.88, 1.0))
	_fill_rect(spec, 4, counter_y, w - 8, counter_h, Color(0.85, 0.85, 0.85, 1.0))
	# Under-counter cyan neon strip
	_fill_rect(glow, 5, counter_y + counter_h - 2, w - 10, 2, Color(0.18, 0.92, 1.0, 0.95))
	_fill_rect(diff, 5, counter_y + counter_h - 2, w - 10, 2, Color("#5eead4"))

	# Chrome beer taps & cocktail station
	var tap_count := 4
	for i in tap_count:
		var tx := 22 + int(float(i) * float(w - 44) / float(tap_count - 1))
		_fill_rect(diff, tx - 2, counter_y + 3, 5, 5, Color("#94a3b8"))
		_fill_rect(diff, tx - 1, counter_y + 1, 3, 3, Color("#f8fafc"))
		_fill_rect(spec, tx - 2, counter_y + 1, 5, 7, Color(1, 1, 1, 1))
		_fill_rect(height, tx - 2, counter_y + 1, 5, 7, Color(0.98, 0.98, 0.98, 1.0))

	# Cushioned bar stools along the bottom apron
	var stool_y := counter_y + counter_h + 3
	var stool_count := maxi(4, (w - 24) / 24)
	for i in stool_count:
		var sx := 18 + int(float(i) * float(w - 36) / float(maxi(1, stool_count - 1)))
		_paint_stool(diff, height, spec, sx, stool_y, 5, Color("#be185d"), Color("#f472b6"))

	var result := {
		"canvas": _build_canvas_texture(diff, height, spec, 2.8),
		"glow": ImageTexture.create_from_image(glow),
	}
	_cache[key] = result
	return result


static func table_textures(size_px: Vector2i) -> Dictionary:
	var key := "table_%dx%d" % [size_px.x, size_px.y]
	if _cache.has(key):
		return _cache[key]
	var w := maxi(32, size_px.x)
	var h := maxi(32, size_px.y)
	var diff := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var height := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var glow := Image.create(w, h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.25, 0.25, 0.25, 1.0))
	spec.fill(Color(0.2, 0.2, 0.2, 1.0))
	glow.fill(Color(0, 0, 0, 0))

	var cx := w / 2
	var cy := h / 2

	# 4 corner barstools / lounge chairs
	var offset_x := int(w * 0.28)
	var offset_y := int(h * 0.28)
	for dx in [-offset_x, offset_x]:
		for dy in [-offset_y, offset_y]:
			_paint_stool(diff, height, spec, cx + dx, cy + dy, 6, Color("#1e293b"), Color("#38bdf8"))

	# Round/chamfered walnut & smoked-glass cocktail table in center
	var r := mini(w, h) / 4 + 3
	_fill_circle(diff, cx, cy, r + 1, Color("#0f172a"))
	_fill_circle(diff, cx, cy, r, Color("#334155"))
	_fill_circle(diff, cx, cy, r - 2, Color("#243046"))
	_fill_circle(height, cx, cy, r, Color(0.88, 0.88, 0.88, 1.0))
	_fill_circle(spec, cx, cy, r - 2, Color(0.92, 0.92, 0.92, 1.0))
	# Neon rim accent + bright metal bezel
	_stroke_circle(diff, cx, cy, r, Color("#64748b"))
	_stroke_circle(glow, cx, cy, r - 1, Color(0.35, 0.88, 0.45, 0.48))

	# Glowing tabletop lantern & two cocktail glasses
	_fill_circle(diff, cx, cy, 3, Color("#fde047"))
	_fill_circle(glow, cx, cy, 4, Color(1.0, 0.82, 0.28, 0.95))
	_fill_circle(diff, cx - 6, cy + 3, 2, Color("#22d3ee"))
	_fill_circle(glow, cx - 6, cy + 3, 2, Color(0.2, 0.9, 1.0, 0.65))
	_fill_circle(diff, cx + 6, cy - 3, 2, Color("#f472b6"))
	_fill_circle(glow, cx + 6, cy - 3, 2, Color(0.96, 0.45, 0.72, 0.65))

	var result := {
		"canvas": _build_canvas_texture(diff, height, spec, 2.5),
		"glow": ImageTexture.create_from_image(glow),
	}
	_cache[key] = result
	return result


static func vip_textures(size_px: Vector2i) -> Dictionary:
	var key := "vip_%dx%d" % [size_px.x, size_px.y]
	if _cache.has(key):
		return _cache[key]
	var w := maxi(48, size_px.x)
	var h := maxi(32, size_px.y)
	var diff := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var height := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var glow := Image.create(w, h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.25, 0.25, 0.25, 1.0))
	spec.fill(Color(0.2, 0.2, 0.2, 1.0))
	glow.fill(Color(0, 0, 0, 0))

	# Plush deep purple VIP rug under the booth
	_fill_rect(diff, 2, 2, w - 4, h - 4, Color("#1f0f29"))
	_stroke_rect(diff, 2, 2, w - 4, h - 4, Color("#a855f7"))
	_fill_rect(height, 2, 2, w - 4, h - 4, Color(0.35, 0.35, 0.35, 1.0))

	# U-shaped tufted crimson/magenta velvet banquette sofa
	var sofa_dark := Color("#581c4c")
	var sofa_mid := Color("#831843")
	var sofa_hi := Color("#be185d")
	# Backrest
	_fill_rect(diff, 6, 5, w - 12, 14, sofa_dark)
	_fill_rect(diff, 8, 7, w - 16, 10, sofa_mid)
	_fill_rect(height, 6, 5, w - 12, 14, Color(0.92, 0.92, 0.92, 1.0))
	# Tufted cushions along backrest
	var tuft_count := maxi(4, (w - 20) / 14)
	for i in tuft_count:
		var tx := 12 + int(float(i) * float(w - 28) / float(maxi(1, tuft_count - 1)))
		_fill_circle(diff, tx, 12, 4, sofa_hi)
		_fill_circle(height, tx, 12, 4, Color(1.0, 1.0, 1.0, 1.0))
		_set_px(diff, tx, 12, Color("#facc15"))
		_set_px(height, tx, 12, Color(0.7, 0.7, 0.7, 1.0))

	# Left and right arms
	_fill_rect(diff, 6, 17, 13, h - 24, sofa_dark)
	_fill_rect(diff, 8, 17, 9, h - 26, sofa_mid)
	_fill_rect(height, 6, 17, 13, h - 24, Color(0.86, 0.86, 0.86, 1.0))
	_fill_rect(diff, w - 19, 17, 13, h - 24, sofa_dark)
	_fill_rect(diff, w - 17, 17, 9, h - 26, sofa_mid)
	_fill_rect(height, w - 19, 17, 13, h - 24, Color(0.86, 0.86, 0.86, 1.0))

	# Gold trim piping & neon pink underglow
	_fill_rect(glow, 6, 4, w - 12, 2, Color(1.0, 0.2, 0.55, 0.85))
	_fill_rect(glow, 6, h - 6, 4, 4, Color(1.0, 0.84, 0.25, 0.9))
	_fill_rect(glow, w - 10, h - 6, 4, 4, Color(1.0, 0.84, 0.25, 0.9))
	_fill_circle(diff, 8, h - 4, 2, Color("#facc15"))
	_fill_circle(diff, w - 8, h - 4, 2, Color("#facc15"))

	# Center smoked-glass VIP table with champagne bucket
	var tw := int(w * 0.46)
	var th := int(h * 0.34)
	var tx0 := (w - tw) / 2
	var ty0 := int(h * 0.46)
	_fill_rect(diff, tx0, ty0, tw, th, Color("#0f172a"))
	_stroke_rect(diff, tx0, ty0, tw, th, Color("#facc15"))
	_fill_rect(diff, tx0 + 2, ty0 + 2, tw - 4, th - 4, Color("#1e1b4b"))
	_fill_rect(height, tx0, ty0, tw, th, Color(0.75, 0.75, 0.75, 1.0))
	_fill_rect(spec, tx0 + 2, ty0 + 2, tw - 4, th - 4, Color(0.95, 0.95, 0.95, 1.0))
	# Champagne ice bucket + glowing flutes
	var bx := w / 2
	var by := ty0 + th / 2
	_fill_circle(diff, bx, by, 4, Color("#e2e8f0"))
	_fill_circle(diff, bx, by, 2, Color("#38bdf8"))
	_fill_circle(glow, bx, by, 3, Color(0.98, 0.82, 0.32, 0.8))
	_fill_circle(glow, bx - 8, by + 1, 2, Color(1.0, 0.35, 0.75, 0.75))
	_fill_circle(glow, bx + 8, by - 1, 2, Color(0.25, 0.92, 1.0, 0.75))

	var result := {
		"canvas": _build_canvas_texture(diff, height, spec, 2.8),
		"glow": ImageTexture.create_from_image(glow),
	}
	_cache[key] = result
	return result


static func dj_textures(size_px: Vector2i) -> Dictionary:
	var key := "dj_%dx%d" % [size_px.x, size_px.y]
	if _cache.has(key):
		return _cache[key]
	var w := maxi(48, size_px.x)
	var h := maxi(48, size_px.y)
	var diff := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var height := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var glow := Image.create(w, h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.35, 0.35, 0.35, 1.0))
	spec.fill(Color(0.25, 0.25, 0.25, 1.0))
	glow.fill(Color(0, 0, 0, 0))

	# Elevated stage platform
	_fill_rect(diff, 2, 2, w - 4, h - 4, Color("#111322"))
	_stroke_rect(diff, 2, 2, w - 4, h - 4, Color("#6366f1"))
	_fill_rect(height, 2, 2, w - 4, h - 4, Color(0.65, 0.65, 0.65, 1.0))

	# Flanking subwoofer speaker towers on left & right
	for side_x in [4, w - 16]:
		_fill_rect(diff, side_x, 6, 12, h - 12, Color("#090b14"))
		_stroke_rect(diff, side_x, 6, 12, h - 12, Color("#334155"))
		_fill_rect(height, side_x, 6, 12, h - 12, Color(0.90, 0.90, 0.90, 1.0))
		for cy in [15, h - 16]:
			var cx: int = int(side_x) + 6
			_fill_circle(diff, cx, cy, 4, Color("#1e293b"))
			_stroke_circle(diff, cx, cy, 4, Color("#a855f7"))
			_fill_circle(diff, cx, cy, 2, Color("#0f172a"))
			_fill_circle(height, cx, cy, 4, Color(0.6, 0.6, 0.6, 1.0))
			_fill_circle(glow, cx, cy, 2, Color(0.66, 0.42, 1.0, 0.65))

	# Central DJ Console Desk
	var desk_x := 17
	var desk_w := w - 34
	var desk_y := int(h * 0.42)
	var desk_h := int(h * 0.40)
	_fill_rect(diff, desk_x, desk_y, desk_w, desk_h, Color("#1e1b38"))
	_stroke_rect(diff, desk_x, desk_y, desk_w, desk_h, Color("#22d3ee"))
	_fill_rect(height, desk_x, desk_y, desk_w, desk_h, Color(0.88, 0.88, 0.88, 1.0))
	_fill_rect(spec, desk_x, desk_y, desk_w, desk_h, Color(0.8, 0.8, 0.8, 1.0))

	# Dual turntables
	var left_tt := desk_x + 7
	var right_tt := desk_x + desk_w - 8
	var tt_y := desk_y + desk_h / 2
	for tx in [left_tt, right_tt]:
		_fill_circle(diff, tx, tt_y, 5, Color("#020617"))
		_stroke_circle(diff, tx, tt_y, 5, Color("#38bdf8"))
		_fill_circle(diff, tx, tt_y, 2, Color("#f472b6"))
		_fill_circle(glow, tx, tt_y, 2, Color(0.95, 0.35, 0.72, 0.85))
		_fill_circle(spec, tx, tt_y, 5, Color(0.9, 0.9, 0.9, 1.0))

	# Center glowing mixer faders
	var mx := w / 2 - 4
	_fill_rect(diff, mx, desk_y + 3, 8, desk_h - 6, Color("#0f172a"))
	for fy in range(desk_y + 5, desk_y + desk_h - 5, 4):
		_fill_rect(glow, mx + 1, fy, 6, 2, Color(0.2, 0.95, 0.88, 0.9))

	# Front neon truss rail glow
	_fill_rect(glow, 6, h - 5, w - 12, 2, Color(0.65, 0.38, 1.0, 0.95))

	var result := {
		"canvas": _build_canvas_texture(diff, height, spec, 2.8),
		"glow": ImageTexture.create_from_image(glow),
	}
	_cache[key] = result
	return result


static func entrance_texture(size_px: Vector2i) -> Dictionary:
	var key := "entrance_%dx%d" % [size_px.x, size_px.y]
	if _cache.has(key):
		return _cache[key]
	var w := maxi(32, size_px.x * 2)
	var h := maxi(32, size_px.y)
	var diff := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var height := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var spec := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var glow := Image.create(w, h, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.4, 0.4, 0.4, 1.0))
	spec.fill(Color(0.3, 0.3, 0.3, 1.0))
	glow.fill(Color(0, 0, 0, 0))

	# Red/magenta velvet carpet runner leading inside
	var rw := int(w * 0.52)
	var rx := (w - rw) / 2
	_fill_rect(diff, rx, 2, rw, h - 4, Color("#6b1038"))
	_fill_rect(diff, rx + 2, 2, rw - 4, h - 4, Color("#881337"))
	_fill_rect(diff, rx, 2, 2, h - 4, Color("#facc15"))
	_fill_rect(diff, rx + rw - 2, 2, 2, h - 4, Color("#facc15"))

	# Gold stanchion posts & neon arch lights
	for px in [rx - 4, rx + rw + 2]:
		_fill_circle(diff, px, h / 2, 3, Color("#eab308"))
		_fill_circle(height, px, h / 2, 3, Color(0.95, 0.95, 0.95, 1.0))
		_fill_circle(spec, px, h / 2, 3, Color(1, 1, 1, 1))
		_fill_circle(glow, px, h / 2, 3, Color(0.29, 0.87, 0.50, 0.9))

	# Threshold neon welcome strip
	_fill_rect(glow, rx + 3, h - 5, rw - 6, 3, Color(0.29, 0.87, 0.50, 0.95))

	var result := {
		"canvas": _build_canvas_texture(diff, height, spec, 2.4),
		"glow": ImageTexture.create_from_image(glow),
	}
	_cache[key] = result
	return result


static func guest_texture(segment_id: String, variant: int = 0) -> CanvasTexture:
	var key := "guest_%s_%d" % [segment_id, variant % 4]
	if _cache.has(key):
		return _cache[key]

	var s := 24
	var diff := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var height := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var spec := Image.create(s, s, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.3, 0.3, 0.3, 1.0))
	spec.fill(Color(0.2, 0.2, 0.2, 1.0))

	var jackets := {
		"poor": [Color("#475569"), Color("#3f4e4f"), Color("#52525b"), Color("#334155")],
		"low": [Color("#2563eb"), Color("#0891b2"), Color("#4f46e5"), Color("#0284c7")],
		"medium": [Color("#ec4899"), Color("#8b5cf6"), Color("#14b8a6"), Color("#f97316")],
		"wealthy": [Color("#facc15"), Color("#e2e8f0"), Color("#c084fc"), Color("#38bdf8")],
		"vip_special": [Color("#fde047"), Color("#f43f5e"), Color("#fbbf24"), Color("#e879f9")],
	}
	var hair_palette := [
		Color("#1e1b18"), Color("#5c3a21"), Color("#d97706"),
		Color("#f472b6"), Color("#38bdf8"), Color("#e2e8f0"),
	]
	var skin_palette := [
		Color("#f1c27d"), Color("#e0ac69"), Color("#ffdbac"), Color("#c68642"),
	]

	var seg_list: Array = jackets.get(segment_id, jackets["medium"])
	var jacket: Color = seg_list[variant % seg_list.size()]
	var hair: Color = hair_palette[(variant + segment_id.length()) % hair_palette.size()]
	var skin: Color = skin_palette[variant % skin_palette.size()]

	# Subtle ground drop-shadow
	_fill_ellipse(diff, 12, 19, 7, 4, Color(0.0, 0.0, 0.0, 0.45))

	# Legs / shoes
	_fill_rect(diff, 9, 16, 2, 4, Color("#0f172a"))
	_fill_rect(diff, 13, 16, 2, 4, Color("#0f172a"))

	# Shoulders & stylized jacket torso
	_fill_ellipse(diff, 12, 14, 7, 5, jacket.darkened(0.28))
	_fill_ellipse(diff, 12, 13, 6, 4, jacket)
	_fill_ellipse(height, 12, 13, 7, 5, Color(0.82, 0.82, 0.82, 1.0))

	# Shirt / collar / tie highlight
	_fill_rect(diff, 11, 11, 2, 4, jacket.lightened(0.45))
	if segment_id == "wealthy" or segment_id == "vip_special":
		_fill_rect(spec, 9, 11, 6, 5, Color(0.85, 0.85, 0.85, 1.0))

	# Head & face
	_fill_circle(diff, 12, 8, 4, skin)
	_fill_circle(height, 12, 8, 4, Color(0.96, 0.96, 0.96, 1.0))

	# Hair crown
	_fill_ellipse(diff, 12, 6, 4, 3, hair)
	if segment_id == "vip_special":
		# Gold crown / glowing shades for special VIPs
		_fill_rect(diff, 9, 3, 6, 2, Color("#fde047"))
		_set_px(diff, 10, 2, Color("#fde047"))
		_set_px(diff, 12, 2, Color("#fde047"))
		_set_px(diff, 14, 2, Color("#fde047"))
		_fill_rect(diff, 9, 8, 6, 2, Color("#020617"))
		_set_px(diff, 10, 8, Color("#38bdf8"))
		_set_px(diff, 13, 8, Color("#f472b6"))
		_fill_rect(spec, 9, 2, 6, 3, Color(1, 1, 1, 1))
	elif segment_id == "wealthy":
		# Sleek dark sunglasses
		_fill_rect(diff, 9, 8, 6, 2, Color("#0f172a"))
		_set_px(diff, 10, 8, Color("#94a3b8"))
		_set_px(diff, 13, 8, Color("#94a3b8"))
	else:
		# Crisp pixel eyes
		_set_px(diff, 10, 8, Color("#0f172a"))
		_set_px(diff, 14, 8, Color("#0f172a"))

	var tex := _build_canvas_texture(diff, height, spec, 2.2)
	_cache[key] = tex
	return tex


static func staff_texture(role: String) -> CanvasTexture:
	var key := "staff_%s" % role
	if _cache.has(key):
		return _cache[key]
	var s := 24
	var diff := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var height := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var spec := Image.create(s, s, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.35, 0.35, 0.35, 1.0))
	spec.fill(Color(0.25, 0.25, 0.25, 1.0))

	_fill_ellipse(diff, 12, 19, 7, 4, Color(0, 0, 0, 0.45))

	if role == "dj":
		_fill_ellipse(diff, 12, 14, 7, 5, Color("#4c1d95"))
		_fill_ellipse(diff, 12, 13, 6, 4, Color("#7c3aed"))
		_fill_ellipse(height, 12, 13, 7, 5, Color(0.86, 0.86, 0.86, 1.0))
		_fill_circle(diff, 12, 8, 4, Color("#f1c27d"))
		_fill_circle(height, 12, 8, 4, Color(0.96, 0.96, 0.96, 1.0))
		_fill_ellipse(diff, 12, 5, 4, 2, Color("#0f172a"))
		# Glowing cyan/magenta DJ headphones
		_fill_rect(diff, 7, 6, 2, 5, Color("#22d3ee"))
		_fill_rect(diff, 15, 6, 2, 5, Color("#f472b6"))
		_fill_rect(diff, 8, 4, 8, 2, Color("#e2e8f0"))
		_fill_rect(diff, 9, 8, 6, 2, Color("#020617"))
		_fill_rect(spec, 7, 4, 10, 7, Color(1, 1, 1, 1))
	elif role == "bartender":
		_fill_ellipse(diff, 12, 14, 7, 5, Color("#0f172a"))
		_fill_ellipse(diff, 12, 13, 6, 4, Color("#1e293b"))
		_fill_rect(diff, 10, 11, 4, 5, Color("#f8fafc"))
		_fill_rect(diff, 10, 11, 4, 2, Color("#22d3ee")) # cyan bowtie
		_fill_ellipse(height, 12, 13, 7, 5, Color(0.86, 0.86, 0.86, 1.0))
		_fill_circle(diff, 12, 8, 4, Color("#ffdbac"))
		_fill_circle(height, 12, 8, 4, Color(0.96, 0.96, 0.96, 1.0))
		_fill_ellipse(diff, 12, 5, 4, 2, Color("#5c3a21"))
		_set_px(diff, 10, 8, Color("#0f172a"))
		_set_px(diff, 14, 8, Color("#0f172a"))
	else: # bouncer
		_fill_ellipse(diff, 12, 14, 8, 5, Color("#090d16"))
		_fill_ellipse(diff, 12, 13, 7, 4, Color("#1e293b"))
		_fill_rect(diff, 11, 11, 2, 5, Color("#e2e8f0"))
		_fill_ellipse(height, 12, 13, 8, 5, Color(0.9, 0.9, 0.9, 1.0))
		_fill_circle(diff, 12, 8, 4, Color("#c68642"))
		_fill_circle(height, 12, 8, 4, Color(0.96, 0.96, 0.96, 1.0))
		_fill_rect(diff, 9, 8, 6, 2, Color("#020617"))
		_set_px(diff, 16, 9, Color("#4ade80")) # earpiece LED

	var tex := _build_canvas_texture(diff, height, spec, 2.2)
	_cache[key] = tex
	return tex


static func emotion_badge_texture(emotion_id: String) -> ImageTexture:
	var key := "badge_%s" % emotion_id
	if _cache.has(key):
		return _cache[key]
	var s := 14
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_fill_circle(img, 7, 7, 6, Color(0.05, 0.06, 0.14, 0.92))
	_stroke_circle(img, 7, 7, 6, Color(0.35, 0.85, 1.0, 0.85))
	match emotion_id:
		"love":
			for p in [Vector2i(5, 5), Vector2i(8, 5), Vector2i(6, 6), Vector2i(7, 6), Vector2i(6, 7), Vector2i(7, 7), Vector2i(5, 6), Vector2i(8, 6), Vector2i(6, 8), Vector2i(7, 8)]:
				_set_px(img, p.x, p.y, Color("#fb7185"))
		"royal":
			_fill_rect(img, 4, 7, 6, 3, Color("#fde047"))
			_set_px(img, 4, 5, Color("#fde047"))
			_set_px(img, 7, 4, Color("#fde047"))
			_set_px(img, 9, 5, Color("#fde047"))
		"toast":
			_fill_rect(img, 4, 4, 2, 4, Color("#fde047"))
			_fill_rect(img, 8, 4, 2, 4, Color("#38bdf8"))
			_fill_rect(img, 6, 8, 2, 2, Color("#e2e8f0"))
		"party":
			_fill_circle(img, 7, 7, 2, Color("#f472b6"))
			_set_px(img, 4, 4, Color("#fde047"))
			_set_px(img, 10, 4, Color("#22d3ee"))
			_set_px(img, 4, 10, Color("#a3e635"))
			_set_px(img, 10, 10, Color("#f472b6"))
		"laugh":
			_fill_circle(img, 7, 7, 3, Color("#facc15"))
			_fill_rect(img, 5, 7, 4, 2, Color("#422006"))
		_: # dance / music note
			_fill_rect(img, 6, 4, 1, 5, Color("#22d3ee"))
			_fill_rect(img, 7, 4, 3, 1, Color("#22d3ee"))
			_fill_rect(img, 9, 4, 1, 4, Color("#22d3ee"))
			_fill_circle(img, 5, 9, 1, Color("#f472b6"))
			_fill_circle(img, 8, 8, 1, Color("#f472b6"))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func radial_light_texture(size_px: int = 256) -> GradientTexture2D:
	var key := "radial_light_%d" % size_px
	if _cache.has(key):
		return _cache[key]
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.85, 0.85, 0.85, 0.62),
		Color(0.38, 0.38, 0.38, 0.22),
		Color(0.0, 0.0, 0.0, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.64, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = size_px
	tex.height = size_px
	_cache[key] = tex
	return tex


static func flat_circle_texture(size_px: int = 128) -> ImageTexture:
	var key := "flat_circle_%d" % size_px
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := float(size_px) * 0.5
	var radius := float(size_px) * 0.5 - 1.0
	for y in size_px:
		for x in size_px:
			var d := Vector2(float(x) + 0.5 - center, float(y) + 0.5 - center).length()
			var a := clampf(radius + 0.5 - d, 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func disco_gobo_texture(size_px: int = 256) -> ImageTexture:
	var key := "disco_gobo_%d" % size_px
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := Vector2(size_px, size_px) * 0.5
	var max_r := float(size_px) * 0.48
	# Concentric rings of mirror-ball facets
	for ring in range(1, 6):
		var r := max_r * (float(ring) / 5.4)
		var count := 6 + ring * 5
		for i in count:
			var ang := TAU * float(i) / float(count) + float(ring) * 0.35
			var pos := center + Vector2(cos(ang), sin(ang)) * r
			var spot_r := 4 + (ring % 2) * 2
			var fade := 1.0 - (r / max_r) * 0.45
			_fill_soft_dot(img, int(pos.x), int(pos.y), spot_r, Color(1, 1, 1, fade))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func particle_dot_texture(size_px: int = 16) -> ImageTexture:
	var key := "pdot_%d" % size_px
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_fill_soft_dot(img, size_px / 2, size_px / 2, size_px / 2 - 1, Color.WHITE)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


# --- Internal pixel-art & normal-map builders ---

static func _paint_slate_tile(diff: Image, height: Image, spec: Image, ox: int, oy: int, s: int, variant: int) -> void:
	for y in s:
		for x in s:
			var edge := (x == 0 or y == 0 or x == s - 1 or y == s - 1)
			var inner_bevel := (x == 1 or y == 1)
			var n := _hash2(x + variant * 17, y + variant * 31)
			var base := Color(0.155, 0.175, 0.285)
			if variant == 1:
				base = Color(0.145, 0.165, 0.270)
			elif variant == 2:
				base = Color(0.170, 0.188, 0.305)
			var c := base.lightened((n - 0.5) * 0.14)
			var h_val := 0.52 + (n - 0.5) * 0.08
			var sp := 0.34 + n * 0.22
			if edge:
				c = Color(0.06, 0.07, 0.12)
				h_val = 0.22
				sp = 0.10
			elif inner_bevel:
				c = c.lightened(0.22)
				h_val = 0.68
				sp = 0.48
			# Subtle diagonal stone vein on variant 3
			if variant == 3 and absi((x + y) - s) <= 1 and n > 0.35:
				c = c.darkened(0.15)
				h_val = 0.40
			diff.set_pixel(ox + x, oy + y, c)
			height.set_pixel(ox + x, oy + y, Color(h_val, h_val, h_val, 1.0))
			spec.set_pixel(ox + x, oy + y, Color(sp, sp, sp, 1.0))


static func _paint_carpet_tile(diff: Image, height: Image, spec: Image, ox: int, oy: int, s: int, variant: int) -> void:
	for y in s:
		for x in s:
			var weave := ((x + y) % 2 == 0)
			var diamond := ((x + y) % 8 == 0 or (x - y + 64) % 8 == 0)
			var c := Color("#1c112b") if weave else Color("#241536")
			if variant == 1 and diamond:
				c = Color("#3b1c54")
			diff.set_pixel(ox + x, oy + y, c)
			var h_val := 0.54 if weave else 0.48
			height.set_pixel(ox + x, oy + y, Color(h_val, h_val, h_val, 1.0))
			spec.set_pixel(ox + x, oy + y, Color(0.12, 0.12, 0.12, 1.0))


static func _paint_dancefloor_base_tile(diff: Image, height: Image, spec: Image, ox: int, oy: int, s: int) -> void:
	for y in s:
		for x in s:
			var sub_x := x % 16
			var sub_y := y % 16
			var border := (sub_x == 0 or sub_y == 0 or sub_x == 15 or sub_y == 15)
			var c := Color("#070914") if border else Color("#12172c")
			var h_val := 0.32 if border else 0.64
			var sp := 0.2 if border else 0.85
			diff.set_pixel(ox + x, oy + y, c)
			height.set_pixel(ox + x, oy + y, Color(h_val, h_val, h_val, 1.0))
			spec.set_pixel(ox + x, oy + y, Color(sp, sp, sp, 1.0))


static func _paint_entrance_tile(diff: Image, height: Image, spec: Image, ox: int, oy: int, s: int) -> void:
	for y in s:
		for x in s:
			var border := (x < 3 or x >= s - 3)
			var rib := (y % 4 == 0)
			var c := Color("#a16207") if border else (Color("#581c3a") if rib else Color("#7f1d4a"))
			diff.set_pixel(ox + x, oy + y, c)
			var h_val := 0.65 if border else (0.46 if rib else 0.56)
			height.set_pixel(ox + x, oy + y, Color(h_val, h_val, h_val, 1.0))
			spec.set_pixel(ox + x, oy + y, Color(0.5 if border else 0.18, 0.5 if border else 0.18, 0.5 if border else 0.18, 1.0))


static func _paint_wall_tile(diff: Image, height: Image, spec: Image, ox: int, oy: int, s: int, variant: int) -> void:
	for y in s:
		for x in s:
			# Sleek upholstered club wall panels with brass/neon trim
			var seam := (x % 16 == 0) or (y == 0 or y == s - 1)
			var cushion := (x % 16 > 2 and x % 16 < 14 and y > 3 and y < s - 5)
			var n := _hash2(x + variant * 13, y + variant * 7)
			var c := Color("#1c1733") if seam else (Color("#342959") if cushion else Color("#282047")).lightened((n - 0.5) * 0.10)
			if y >= s - 4:
				c = Color("#22d3ee") if (variant == 1 and y == s - 2) else Color("#433875")
			diff.set_pixel(ox + x, oy + y, c)
			var h_val := 0.30 if seam else (0.82 if cushion else 0.65)
			height.set_pixel(ox + x, oy + y, Color(h_val, h_val, h_val, 1.0))
			spec.set_pixel(ox + x, oy + y, Color(0.35, 0.35, 0.35, 1.0))


static func _paint_pillar_tile(diff: Image, height: Image, spec: Image, ox: int, oy: int, s: int) -> void:
	for y in s:
		for x in s:
			var rim := (x <= 2 or y <= 2 or x >= s - 3 or y >= s - 3)
			var c := Color("#4c3b7a") if rim else Color("#282047")
			diff.set_pixel(ox + x, oy + y, c)
			var h_val := 0.88 if rim else 0.70
			height.set_pixel(ox + x, oy + y, Color(h_val, h_val, h_val, 1.0))
			spec.set_pixel(ox + x, oy + y, Color(0.55, 0.55, 0.55, 1.0))


static func _paint_stool(diff: Image, height: Image, spec: Image, cx: int, cy: int, r: int, rim_col: Color, pad_col: Color) -> void:
	_fill_circle(diff, cx, cy, r, rim_col)
	_fill_circle(diff, cx, cy, maxi(1, r - 2), pad_col)
	_fill_circle(height, cx, cy, r, Color(0.84, 0.84, 0.84, 1.0))
	_fill_circle(spec, cx, cy, r - 1, Color(0.55, 0.55, 0.55, 1.0))


static func _build_canvas_texture(diff: Image, height: Image, spec: Image, bump_strength: float) -> CanvasTexture:
	var normal := _height_to_normal(height, bump_strength)
	var ct := CanvasTexture.new()
	ct.diffuse_texture = ImageTexture.create_from_image(diff)
	ct.normal_texture = ImageTexture.create_from_image(normal)
	ct.specular_texture = ImageTexture.create_from_image(spec)
	ct.specular_color = Color(0.85, 0.90, 1.0, 1.0)
	ct.specular_shininess = 0.65
	ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return ct


static func _height_to_normal(height: Image, strength: float) -> Image:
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


static func _hash2(x: int, y: int) -> float:
	var n := (x * 374761393 + y * 668265263) ^ 0x5bd1e995
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0x7fffffff) / 2147483647.0


static func _set_px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, col)


static func _fill_rect(img: Image, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	var x1 := mini(img.get_width(), x0 + w)
	var y1 := mini(img.get_height(), y0 + h)
	for y in range(maxi(0, y0), y1):
		for x in range(maxi(0, x0), x1):
			img.set_pixel(x, y, col)


static func _stroke_rect(img: Image, x0: int, y0: int, w: int, h: int, col: Color) -> void:
	for x in range(x0, x0 + w):
		_set_px(img, x, y0, col)
		_set_px(img, x, y0 + h - 1, col)
	for y in range(y0, y0 + h):
		_set_px(img, x0, y, col)
		_set_px(img, x0 + w - 1, y, col)


static func _fill_circle(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	var r2 := r * r
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r2:
				_set_px(img, x, y, col)


static func _stroke_circle(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	var r_out := r * r
	var r_in := maxi(0, (r - 1) * (r - 1))
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			var d2 := (x - cx) * (x - cx) + (y - cy) * (y - cy)
			if d2 <= r_out and d2 >= r_in:
				_set_px(img, x, y, col)


static func _fill_ellipse(img: Image, cx: int, cy: int, rx: int, ry: int, col: Color) -> void:
	var rx2 := maxf(1.0, float(rx * rx))
	var ry2 := maxf(1.0, float(ry * ry))
	for y in range(cy - ry, cy + ry + 1):
		for x in range(cx - rx, cx + rx + 1):
			var dx := float(x - cx)
			var dy := float(y - cy)
			if (dx * dx) / rx2 + (dy * dy) / ry2 <= 1.0:
				_set_px(img, x, y, col)


static func _fill_soft_dot(img: Image, cx: int, cy: int, r: int, col: Color) -> void:
	var fr := maxf(1.0, float(r))
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			var d := Vector2(float(x - cx), float(y - cy)).length() / fr
			if d <= 1.0:
				var a := pow(1.0 - d, 1.8) * col.a
				if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
					var prev := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(col.r, col.g, col.b, maxf(prev.a, a)))
