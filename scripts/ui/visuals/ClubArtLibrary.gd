class_name ClubArtLibrary
extends RefCounted

## Cached procedural HD art facade for the club venue. Tiles, furniture and
## FX textures are generated once by the dedicated art builders and reused
## across layout rebuilds.

const TileArt = preload("res://scripts/ui/visuals/ClubTileArt.gd")
const FurnitureArt = preload("res://scripts/ui/visuals/ClubFurnitureArt.gd")
const FxArt = preload("res://scripts/ui/visuals/ClubFxArt.gd")
const P = preload("res://scripts/ui/visuals/ClubPaint.gd")

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


# --- Surfaces and furniture (cached wrappers) -------------------------------

static func floor_tileset(cell_px: int = 32) -> TileSet:
	var key := "tileset_%d" % cell_px
	if not _cache.has(key):
		_cache[key] = TileArt.floor_tileset(cell_px)
	return _cache[key]


static func floor_surface_texture(tile_px: int = 256) -> CanvasTexture:
	var key := "floor_surface_%d" % tile_px
	if not _cache.has(key):
		_cache[key] = TileArt.floor_surface_texture(tile_px)
	return _cache[key]


static func bar_textures(size_px: Vector2i) -> Dictionary:
	var key := "bar_%dx%d" % [size_px.x, size_px.y]
	if not _cache.has(key):
		_cache[key] = FurnitureArt.bar_textures(size_px)
	return _cache[key]


static func table_textures(size_px: Vector2i) -> Dictionary:
	var key := "table_%dx%d" % [size_px.x, size_px.y]
	if not _cache.has(key):
		_cache[key] = FurnitureArt.table_textures(size_px)
	return _cache[key]


static func vip_textures(size_px: Vector2i) -> Dictionary:
	var key := "vip_%dx%d" % [size_px.x, size_px.y]
	if not _cache.has(key):
		_cache[key] = FurnitureArt.vip_textures(size_px)
	return _cache[key]


static func dj_textures(size_px: Vector2i) -> Dictionary:
	var key := "dj_%dx%d" % [size_px.x, size_px.y]
	if not _cache.has(key):
		_cache[key] = FurnitureArt.dj_textures(size_px)
	return _cache[key]


static func entrance_texture(size_px: Vector2i) -> Dictionary:
	var key := "entrance_%dx%d" % [size_px.x, size_px.y]
	if not _cache.has(key):
		_cache[key] = FurnitureArt.entrance_textures(size_px)
	return _cache[key]


# --- FX textures -------------------------------------------------------------

static func guest_aura_texture(size_px: int = 64) -> ImageTexture:
	var key := "guest_aura_%d" % size_px
	if not _cache.has(key):
		_cache[key] = FxArt.guest_aura_texture(size_px)
	return _cache[key]


static func vip_halo_texture(size_px: int = 96) -> ImageTexture:
	var key := "vip_halo_%d" % size_px
	if not _cache.has(key):
		_cache[key] = FxArt.vip_halo_texture(size_px)
	return _cache[key]


static func guest_backdrop_texture(size_px: int = 48) -> ImageTexture:
	var key := "guest_backdrop_%d" % size_px
	if not _cache.has(key):
		_cache[key] = FxArt.guest_backdrop_texture(size_px)
	return _cache[key]


static func sparkle_texture(size_px: int = 32) -> ImageTexture:
	var key := "sparkle_%d" % size_px
	if not _cache.has(key):
		_cache[key] = FxArt.sparkle_texture(size_px)
	return _cache[key]


static func payment_ring_texture(size_px: int = 96) -> ImageTexture:
	var key := "payment_ring_%d" % size_px
	if not _cache.has(key):
		_cache[key] = FxArt.payment_ring_texture(size_px)
	return _cache[key]


static func particle_dot_texture(size_px: int = 24) -> ImageTexture:
	var key := "pdot_%d" % size_px
	if not _cache.has(key):
		_cache[key] = FxArt.particle_dot_texture(size_px)
	return _cache[key]


static func bokeh_texture(size_px: int = 32) -> ImageTexture:
	var key := "bokeh_%d" % size_px
	if not _cache.has(key):
		_cache[key] = FxArt.bokeh_texture(size_px)
	return _cache[key]


static func drink_icon_texture(variant: int = 0) -> ImageTexture:
	var k := posmod(variant, 4)
	var key := "drink_hd_%d" % k
	if not _cache.has(key):
		_cache[key] = FxArt.drink_icon_texture(k)
	return _cache[key]


static func disco_ball_texture(size_px: int = 56) -> ImageTexture:
	var key := "disco_ball_%d" % size_px
	if not _cache.has(key):
		_cache[key] = FxArt.disco_ball_texture(size_px)
	return _cache[key]


# --- Light textures ----------------------------------------------------------

static func radial_light_texture(size_px: int = 256) -> GradientTexture2D:
	var key := "radial_light_%d" % size_px
	if _cache.has(key):
		return _cache[key]
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.92, 0.92, 0.92, 0.72),
		Color(0.48, 0.48, 0.48, 0.28),
		Color(0.0, 0.0, 0.0, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.26, 0.62, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = size_px
	tex.height = size_px
	_cache[key] = tex
	return tex


static func blurred_circle_texture(size_px: int = 160) -> ImageTexture:
	var key := "blurred_circle_%d" % size_px
	if _cache.has(key):
		return _cache[key]
	var tex := particle_dot_texture(size_px)
	_cache[key] = tex
	return tex


# --- Procedural HD fallbacks for guest, staff and emotion icons --------------

static func guest_texture(segment_id: String, variant: int = 0) -> CanvasTexture:
	var key := "guest_%s_%d" % [segment_id, variant % 4]
	if _cache.has(key):
		return _cache[key]
	var s := 48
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

	P.fill_soft_ellipse(diff, 24.0, 40.0, 15.0, 7.0, Color(0.0, 0.0, 0.02, 0.5), 1.5)
	P.fill_round_rect(diff, 18, 32, 4, 8, 1.5, Color("#0f172a"))
	P.fill_round_rect(diff, 26, 32, 4, 8, 1.5, Color("#0f172a"))
	P.fill_ellipse(diff, 24, 28, 14, 10, jacket.darkened(0.28))
	P.fill_ellipse(diff, 24, 26, 12, 8, jacket)
	P.fill_ellipse(height, 24, 26, 14, 10, Color(0.84, 0.84, 0.84, 1.0))
	P.fill_ellipse(spec, 24, 26, 12, 8, Color(0.58, 0.58, 0.58, 1.0))
	P.fill_rect(diff, 22, 22, 4, 8, jacket.lightened(0.45))
	# Round collar highlight
	P.fill_circle(diff, 24, 23, 2, jacket.lightened(0.2))
	P.fill_circle(diff, 24, 16, 8, skin)
	P.fill_circle(height, 24, 16, 8, Color(0.96, 0.96, 0.96, 1.0))
	P.fill_ellipse(diff, 24, 11, 8, 5, hair)
	if segment_id == "vip_special":
		P.fill_round_rect(diff, 16, 5, 16, 4, 1.5, Color("#fde047"))
		P.fill_circle(diff, 20, 4, 2, Color("#fde047"))
		P.fill_circle(diff, 24, 3, 2, Color("#fde047"))
		P.fill_circle(diff, 28, 4, 2, Color("#fde047"))
		P.fill_round_rect(diff, 17, 15, 14, 5, 2.0, Color("#020617"))
		P.fill_circle(diff, 20, 17, 1, Color("#38bdf8"))
		P.fill_circle(diff, 28, 17, 1, Color("#f472b6"))
		P.fill_circle(spec, 24, 16, 8, Color(0.72, 0.72, 0.72, 1.0))
	elif segment_id == "wealthy":
		P.fill_round_rect(diff, 17, 15, 14, 4, 2.0, Color("#0f172a"))
		P.fill_circle(diff, 20, 17, 1, Color("#94a3b8"))
		P.fill_circle(diff, 28, 17, 1, Color("#94a3b8"))
	else:
		P.fill_circle(diff, 21, 16, 1, Color("#0f172a"))
		P.fill_circle(diff, 27, 16, 1, Color("#0f172a"))

	var tex := P.build_canvas_texture(diff, height, spec, 2.2, Color(0.86, 0.90, 1.0), 0.68)
	_cache[key] = tex
	return tex


static func staff_texture(role: String) -> CanvasTexture:
	var key := "staff_%s" % role
	if _cache.has(key):
		return _cache[key]
	var s := 48
	var diff := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var height := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var spec := Image.create(s, s, false, Image.FORMAT_RGBA8)
	diff.fill(Color(0, 0, 0, 0))
	height.fill(Color(0.35, 0.35, 0.35, 1.0))
	spec.fill(Color(0.25, 0.25, 0.25, 1.0))
	P.fill_soft_ellipse(diff, 24.0, 39.0, 14.0, 6.0, Color(0.0, 0.0, 0.02, 0.5), 1.5)

	if role == "dj":
		P.fill_ellipse(diff, 24, 28, 14, 10, Color("#4c1d95"))
		P.fill_ellipse(diff, 24, 26, 12, 8, Color("#7c3aed"))
		P.fill_ellipse(height, 24, 26, 14, 10, Color(0.86, 0.86, 0.86, 1.0))
		P.fill_circle(diff, 24, 16, 8, Color("#f1c27d"))
		P.fill_circle(height, 24, 16, 8, Color(0.96, 0.96, 0.96, 1.0))
		P.fill_ellipse(diff, 24, 10, 8, 4, Color("#0f172a"))
		P.fill_round_rect(diff, 14, 12, 4, 10, 1.5, Color("#22d3ee"))
		P.fill_round_rect(diff, 30, 12, 4, 10, 1.5, Color("#f472b6"))
		P.fill_round_rect(diff, 16, 8, 16, 4, 2.0, Color("#e2e8f0"))
		P.fill_round_rect(diff, 18, 15, 12, 4, 2.0, Color("#020617"))
		P.fill_circle(diff, 21, 17, 1, Color("#22d3ee"))
		P.fill_circle(diff, 27, 17, 1, Color("#f472b6"))
	else:
		var jacket := Color("#1e293b") if role == "bartender" else Color("#0f172a")
		P.fill_ellipse(diff, 24, 28, 14, 10, Color("#0f172a"))
		P.fill_ellipse(diff, 24, 26, 12, 8, jacket)
		P.fill_ellipse(height, 24, 26, 14, 10, Color(0.86, 0.86, 0.86, 1.0))
		P.fill_rect(diff, 20, 22, 8, 10, Color("#f8fafc"))
		P.fill_rect(diff, 20, 22, 8, 4, Color("#22d3ee") if role == "bartender" else Color("#4ade80"))
		P.fill_circle(diff, 24, 16, 8, Color("#ffdbac") if role == "bartender" else Color("#c68642"))
		P.fill_circle(height, 24, 16, 8, Color(0.96, 0.96, 0.96, 1.0))
		P.fill_ellipse(diff, 24, 10, 8, 4, Color("#5c3a21") if role == "bartender" else Color("#0b0f19"))
		if role == "bartender":
			P.fill_circle(diff, 21, 16, 1, Color("#0f172a"))
			P.fill_circle(diff, 27, 16, 1, Color("#0f172a"))
		else:
			P.fill_round_rect(diff, 18, 15, 12, 4, 2.0, Color("#020617"))
			P.fill_circle(diff, 32, 18, 2, Color("#4ade80"))

	var tex := P.build_canvas_texture(diff, height, spec, 2.2, Color(0.88, 0.92, 1.0), 0.70)
	_cache[key] = tex
	return tex


static func emotion_badge_texture(emotion_id: String) -> ImageTexture:
	var key := "badge_%s" % emotion_id
	if _cache.has(key):
		return _cache[key]
	var s := 28
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	P.fill_circle(img, 14, 14, 12, Color(0.05, 0.06, 0.14, 0.94))
	P.stroke_circle(img, 14, 14, 12, Color(0.35, 0.85, 1.0, 0.9), 2.0)
	match emotion_id:
		"love":
			for p in [Vector2i(10, 10), Vector2i(16, 10), Vector2i(12, 12), Vector2i(14, 12), Vector2i(16, 12), Vector2i(12, 14), Vector2i(14, 14), Vector2i(16, 14), Vector2i(12, 16), Vector2i(14, 16), Vector2i(12, 18), Vector2i(14, 18)]:
				P.fill_circle(img, p.x, p.y, 1, Color("#fb7185"))
		"royal":
			P.fill_round_rect(img, 8, 14, 12, 5, 1.5, Color("#fde047"))
			for px in [8, 14, 20]:
				P.fill_circle(img, px, 10, 2, Color("#fde047"))
		"toast":
			P.fill_round_rect(img, 8, 8, 4, 8, 1.0, Color("#fde047"))
			P.fill_round_rect(img, 16, 8, 4, 8, 1.0, Color("#38bdf8"))
			P.fill_rect(img, 12, 15, 4, 4, Color("#e2e8f0"))
		"party":
			P.fill_circle(img, 14, 14, 4, Color("#f472b6"))
			for p in [Vector2i(8, 8), Vector2i(20, 8), Vector2i(8, 20), Vector2i(20, 20)]:
				P.fill_circle(img, p.x, p.y, 1, Color("#fde047"))
		"laugh":
			P.fill_circle(img, 14, 14, 6, Color("#facc15"))
			P.fill_round_rect(img, 10, 14, 8, 4, 1.5, Color("#422006"))
		_:
			P.fill_rect(img, 12, 8, 2, 10, Color("#22d3ee"))
			P.fill_round_rect(img, 14, 8, 6, 2, 1.0, Color("#22d3ee"))
			P.fill_rect(img, 18, 8, 2, 8, Color("#22d3ee"))
			P.fill_circle(img, 10, 18, 2, Color("#f472b6"))
			P.fill_circle(img, 16, 16, 2, Color("#f472b6"))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex
