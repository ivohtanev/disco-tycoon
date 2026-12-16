class_name VenueWorld2D
extends Node2D

## Real-time Godot 2D club world hosted inside VenueCanvas's SubViewport.
## Uses TileMapLayer, CanvasModulate, normal-mapped CanvasTextures,
## PointLight2D + LightOccluder2D shadows, GPUParticles2D, and reactive
## disco shaders to create an atmospheric 2D nightclub.

const DISCO_FLOOR_SHADER: Shader = preload("res://assets/shaders/disco_floor.gdshader")
const LIGHT_BEAM_SHADER: Shader = preload("res://assets/shaders/light_beam.gdshader")
const ClubArtLibrary = preload("res://scripts/ui/visuals/ClubArtLibrary.gd")

var config: ConfigManager
var layout: LayoutManager
var simulation: SimulationController

var camera: Camera2D
var ambient_modulate: CanvasModulate
var floor_layer: TileMapLayer
var wall_layer: TileMapLayer
var wall_occluders: Node2D
var dancefloor_rect: ColorRect
var dancefloor_material: ShaderMaterial
var furniture_layer: Node2D
var entrance_node: Node2D
var guests_layer: Node2D
var lighting_layer: Node2D
var particles_layer: Node2D

const GUEST_ICON_DIR := "res://assets/icons/people/guests/"
const EMOTION_ICON_DIR := "res://assets/icons/people/emotions/"
const STAFF_ICON_DIR := "res://assets/icons/people/staff/"
const GUEST_ICON_FILES := {
	"poor": "guest_poor.svg",
	"low": "guest_low.svg",
	"medium": "guest_medium.svg",
	"wealthy": "guest_wealthy.svg",
	"vip_special": "guest_vip_special.svg",
}
const GUEST_STYLES := {
	"poor": {"desaturate": 0.9, "tint": Color(0.75, 0.78, 0.85), "scale": 0.86},
	"low": {"desaturate": 0.45, "tint": Color(0.90, 0.93, 0.98), "scale": 0.95},
	"medium": {"desaturate": 0.15, "tint": Color(1.0, 1.0, 1.0), "scale": 1.06},
	"wealthy": {"desaturate": 0.0, "tint": Color(1.0, 0.96, 0.76), "scale": 1.18},
	"vip_special": {"desaturate": 0.0, "tint": Color(1.0, 0.90, 0.52), "scale": 1.30},
}

var _guest_nodes: Dictionary = {} # key "group:idx" -> Dictionary of nodes
var _guest_icons: Dictionary[String, Texture2D] = {}
var _emotion_icons: Dictionary[String, Texture2D] = {}
var _staff_icons: Dictionary[String, Texture2D] = {}
var _furniture_nodes: Dictionary = {} # object_id -> Dictionary
var _spotlights: Array[Dictionary] = []
var _disco_gobo_light: PointLight2D
var _disco_ball_sprite: Sprite2D
var _haze_particles: GPUParticles2D
var _disco_particles: GPUParticles2D
var _payment_burst_pool: Array[GPUParticles2D] = []
var _burst_cursor: int = 0

var _layout_signature: String = ""
var _last_cell_px: int = 0
var _last_grid_size: Vector2i = Vector2i.ZERO
var _anim_time: float = 0.0
var _unshaded_mat: CanvasItemMaterial
var _add_unshaded_mat: CanvasItemMaterial
var _drink_cache: Dictionary = {}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_unshaded_mat = CanvasItemMaterial.new()
	_unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED

	_add_unshaded_mat = CanvasItemMaterial.new()
	_add_unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_add_unshaded_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	camera = Camera2D.new()
	camera.enabled = true
	add_child(camera)

	ambient_modulate = CanvasModulate.new()
	ambient_modulate.color = Color(0.70, 0.68, 0.88, 1.0)
	add_child(ambient_modulate)

	floor_layer = TileMapLayer.new()
	floor_layer.z_index = -10
	floor_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(floor_layer)

	wall_layer = TileMapLayer.new()
	wall_layer.z_index = -8
	wall_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(wall_layer)

	wall_occluders = Node2D.new()
	add_child(wall_occluders)

	dancefloor_material = ShaderMaterial.new()
	dancefloor_material.shader = DISCO_FLOOR_SHADER
	dancefloor_rect = ColorRect.new()
	dancefloor_rect.material = dancefloor_material
	dancefloor_rect.z_index = -7
	dancefloor_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dancefloor_rect)

	entrance_node = Node2D.new()
	entrance_node.z_index = -4
	add_child(entrance_node)

	furniture_layer = Node2D.new()
	furniture_layer.z_index = 0
	add_child(furniture_layer)

	guests_layer = Node2D.new()
	guests_layer.z_index = 5
	guests_layer.y_sort_enabled = true
	add_child(guests_layer)

	lighting_layer = Node2D.new()
	lighting_layer.z_index = 12
	add_child(lighting_layer)

	particles_layer = Node2D.new()
	particles_layer.z_index = 15
	add_child(particles_layer)

	_load_people_icons()
	_build_disco_lighting()
	_build_particles()


func setup(config_manager: ConfigManager, layout_manager: LayoutManager, controller: SimulationController) -> void:
	config = config_manager
	layout = layout_manager
	simulation = controller
	if layout != null and not layout.layout_changed.is_connected(rebuild_layout):
		layout.layout_changed.connect(rebuild_layout)
	rebuild_layout()


func update_camera(viewport_size: Vector2, view_offset: Vector2, view_scale: float) -> void:
	if camera == null or layout == null or layout.venue_grid == null:
		return
	var pixel_size := layout.venue_grid.pixel_size()
	if viewport_size.x <= 1.0 or viewport_size.y <= 1.0 or view_scale <= 0.001:
		return
	camera.zoom = Vector2(view_scale, view_scale)
	# Align world origin so screen point = view_offset + world * view_scale
	var screen_center := viewport_size * 0.5
	camera.position = (screen_center - view_offset) / view_scale


func rebuild_layout() -> void:
	if layout == null or layout.venue_grid == null:
		return
	var grid := layout.venue_grid
	var cell_px := grid.cell_size_px
	var grid_size := Vector2i(grid.width, grid.height)
	var pixel_size := grid.pixel_size()

	if cell_px != _last_cell_px:
		var tileset := ClubArtLibrary.floor_tileset(cell_px)
		floor_layer.tile_set = tileset
		wall_layer.tile_set = tileset
		_last_cell_px = cell_px

	_rebuild_tiles_and_walls(grid, cell_px, pixel_size)
	_layout_dancefloor(pixel_size, cell_px)
	_rebuild_entrance(cell_px)
	_rebuild_furniture(cell_px)
	_layout_disco_rig(pixel_size)
	_layout_particles(pixel_size)
	_last_grid_size = grid_size


func update_frame(anim_time: float, emotion_engine: EmotionEngine, alpha: float,
		seated_slots: Dictionary, segment_colors: Dictionary,
		bar_member_fn: Callable, fallback_fn: Callable,
		is_walking_fn: Callable, walk_pose_fn: Callable) -> void:
	_anim_time = anim_time
	if layout == null or layout.venue_grid == null:
		return

	var sig := _compute_layout_signature()
	if sig != _layout_signature:
		_layout_signature = sig
		rebuild_layout()

	_animate_disco_environment()
	_animate_furniture_staff()
	_sync_guests(emotion_engine, alpha, seated_slots, segment_colors,
		bar_member_fn, fallback_fn, is_walking_fn, walk_pose_fn)


func spawn_payment_burst(world_pos: Vector2) -> void:
	if _payment_burst_pool.is_empty():
		return
	var p := _payment_burst_pool[_burst_cursor]
	_burst_cursor = (_burst_cursor + 1) % _payment_burst_pool.size()
	p.position = world_pos
	p.restart()
	p.emitting = true


func _compute_layout_signature() -> String:
	var parts := PackedStringArray([
		"%dx%d@%d:%d,%d" % [layout.width, layout.height, layout.cell_size_px, layout.entrance.x, layout.entrance.y]
	])
	for obj in layout.objects:
		parts.append("%d:%d:%d,%d:%d,%d" % [obj.id, obj.type, obj.cell.x, obj.cell.y, obj.footprint.x, obj.footprint.y])
	return "|".join(parts)


func _rebuild_tiles_and_walls(grid: VenueGrid, cell_px: int, pixel_size: Vector2) -> void:
	floor_layer.clear()
	wall_layer.clear()
	for child in wall_occluders.get_children():
		child.queue_free()

	var center := Vector2(grid.width, grid.height) * 0.5
	var vip_cells := {}
	for obj in layout.objects:
		if obj.type == VenueObject.Type.VIP:
			for dx in range(-1, obj.footprint.x + 1):
				for dy in range(-1, obj.footprint.y + 1):
					vip_cells[obj.cell + Vector2i(dx, dy)] = true

	var dj := _find_first_object(VenueObject.Type.DJ)
	var zone_size := Vector2(cell_px * 8.0, cell_px * 5.0)
	var zone_center := Vector2(float(grid.width) * 0.5, float(grid.height) * 0.30) * float(cell_px)
	if dj != null:
		zone_center = (Vector2(dj.cell) + Vector2(dj.footprint) * 0.5) * float(cell_px) + Vector2(0.0, float(cell_px) * 3.2)
		zone_center.x = clampf(zone_center.x, zone_size.x * 0.55, pixel_size.x - zone_size.x * 0.55)
		zone_center.y = clampf(zone_center.y, zone_size.y * 0.55, pixel_size.y - zone_size.y * 0.55)
	var df_rect := Rect2(zone_center - zone_size * 0.5, zone_size)

	for y in grid.height:
		for x in grid.width:
			var cell := Vector2i(x, y)
			var cell_center := (Vector2(cell) + Vector2(0.5, 0.5)) * float(cell_px)
			var atlas := Vector2i((x * 7 + y * 13) % 4, 0)
			if cell == layout.entrance or cell == layout.entrance + Vector2i(0, -1):
				atlas = Vector2i(3, 1)
			elif vip_cells.has(cell):
				atlas = Vector2i((x + y) % 2, 1)
			elif dj != null and df_rect.has_point(cell_center):
				atlas = Vector2i(2, 1)
			floor_layer.set_cell(cell, 0, atlas)

	# Perimeter walls around (-1..width, -1..height)
	for x in range(-1, grid.width + 1):
		for y in [-1, grid.height]:
			if y == grid.height and x == layout.entrance.x:
				floor_layer.set_cell(Vector2i(x, y), 0, Vector2i(3, 1))
				continue
			var is_corner := (x == -1 or x == grid.width)
			var tile := Vector2i(2, 2) if is_corner else Vector2i(1 if (x % 4 == 0 and y == -1) else 0, 2)
			wall_layer.set_cell(Vector2i(x, y), 0, tile)
	for y in range(0, grid.height):
		for x in [-1, grid.width]:
			if x == layout.entrance.x and y == layout.entrance.y:
				continue
			wall_layer.set_cell(Vector2i(x, y), 0, Vector2i(0, 2))

	# Wall LightOccluders along north, west, east, south (leaving entrance doorway open)
	var ent_x := float(layout.entrance.x) * float(cell_px)
	var ent_w := float(cell_px)
	_add_box_occluder(wall_occluders, Rect2(-cell_px, -cell_px, pixel_size.x + cell_px * 2.0, cell_px))
	_add_box_occluder(wall_occluders, Rect2(-cell_px, 0.0, cell_px, pixel_size.y))
	_add_box_occluder(wall_occluders, Rect2(pixel_size.x, 0.0, cell_px, pixel_size.y))
	if ent_x > 0.0:
		_add_box_occluder(wall_occluders, Rect2(-cell_px, pixel_size.y, ent_x + cell_px, cell_px))
	if ent_x + ent_w < pixel_size.x:
		_add_box_occluder(wall_occluders, Rect2(ent_x + ent_w, pixel_size.y, pixel_size.x - (ent_x + ent_w) + cell_px, cell_px))

	# Illuminated neon wall sconces along north, west and east walls
	for sx in range(2, grid.width - 1, 5):
		var sconce_pos := Vector2((float(sx) + 0.5) * float(cell_px), -3.0)
		var scol := Color("#22d3ee") if (sx % 2 == 0) else Color("#f472b6")
		_add_wall_sconce(sconce_pos, Vector2(22.0, 3.0), scol, Vector2(0.0, 14.0))
	for sy in range(2, grid.height - 1, 5):
		_add_wall_sconce(Vector2(-3.0, (float(sy) + 0.5) * float(cell_px)), Vector2(3.0, 20.0), Color("#a855f7"), Vector2(14.0, 0.0))
		_add_wall_sconce(Vector2(pixel_size.x + 3.0, (float(sy) + 0.5) * float(cell_px)), Vector2(3.0, 20.0), Color("#22d3ee"), Vector2(-14.0, 0.0))


func _layout_dancefloor(pixel_size: Vector2, cell_px: int) -> void:
	var dj := _find_first_object(VenueObject.Type.DJ)
	var zone_size := Vector2(cell_px * 8.0, cell_px * 5.0)
	var zone_center := Vector2(pixel_size.x * 0.5, pixel_size.y * 0.30)
	if dj != null:
		zone_center = (Vector2(dj.cell) + Vector2(dj.footprint) * 0.5) * float(cell_px) + Vector2(0.0, float(cell_px) * 3.2)
		zone_center.x = clampf(zone_center.x, zone_size.x * 0.55, pixel_size.x - zone_size.x * 0.55)
		zone_center.y = clampf(zone_center.y, zone_size.y * 0.55, pixel_size.y - zone_size.y * 0.55)
	dancefloor_rect.position = zone_center - zone_size * 0.5
	dancefloor_rect.size = zone_size
	dancefloor_rect.visible = dj != null
	dancefloor_material.set_shader_parameter("grid_cells", Vector2(8.0, 5.0))


func _rebuild_entrance(cell_px: int) -> void:
	for child in entrance_node.get_children():
		child.queue_free()
	var ent_center := (Vector2(layout.entrance) + Vector2(0.5, 0.5)) * float(cell_px)
	var data := ClubArtLibrary.entrance_texture(Vector2i(cell_px, cell_px))

	var sprite := Sprite2D.new()
	sprite.texture = data["canvas"]
	sprite.position = ent_center
	entrance_node.add_child(sprite)

	var glow := Sprite2D.new()
	glow.texture = data["glow"]
	glow.position = ent_center
	glow.material = _unshaded_mat
	entrance_node.add_child(glow)

	var light := PointLight2D.new()
	light.texture = ClubArtLibrary.radial_light_texture()
	light.color = Color("#4ade80")
	light.energy = 0.85
	light.texture_scale = 1.4
	light.height = 18.0
	light.position = ent_center + Vector2(0.0, -4.0)
	light.shadow_enabled = true
	light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	light.shadow_color = Color(0.05, 0.04, 0.14, 0.36)
	entrance_node.add_child(light)

	# Friendly staff / door host at the entrance
	var bouncer := Sprite2D.new()
	bouncer.texture = _staff_icons.get("waitress", ClubArtLibrary.staff_texture("bouncer"))
	bouncer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	bouncer.material = _unshaded_mat
	var btex := bouncer.texture
	if btex != null:
		var s := 20.0 / maxf(1.0, float(btex.get_width()))
		bouncer.scale = Vector2(s, s)
	bouncer.position = ent_center + Vector2(-float(cell_px) * 0.85, -4.0)
	entrance_node.add_child(bouncer)


func _rebuild_furniture(cell_px: int) -> void:
	for child in furniture_layer.get_children():
		child.queue_free()
	_furniture_nodes.clear()

	for obj in layout.objects:
		var root_node := Node2D.new()
		var size_px := obj.footprint * cell_px
		var rect := Rect2(Vector2(obj.cell) * float(cell_px), Vector2(size_px))
		var center := rect.get_center()
		root_node.position = center
		furniture_layer.add_child(root_node)

		var tex_dict: Dictionary
		var light_color := Color("#22d3ee")
		var light_energy := 0.85
		var light_scale := 1.8
		var cast_shadows := false

		match obj.type:
			VenueObject.Type.BAR:
				tex_dict = ClubArtLibrary.bar_textures(size_px)
				light_color = Color("#22d3ee")
				light_energy = 1.65
				light_scale = 3.2
				cast_shadows = true
			VenueObject.Type.VIP:
				tex_dict = ClubArtLibrary.vip_textures(size_px)
				light_color = Color("#f472b6")
				light_energy = 1.45
				light_scale = 2.4
				cast_shadows = true
			VenueObject.Type.DJ:
				tex_dict = ClubArtLibrary.dj_textures(size_px)
				light_color = Color("#a855f7")
				light_energy = 1.85
				light_scale = 3.1
				cast_shadows = true
			_:
				tex_dict = ClubArtLibrary.table_textures(size_px)
				light_color = Color("#fbbf24")
				light_energy = 1.15
				light_scale = 1.9
		var body_sprite := Sprite2D.new()
		body_sprite.texture = tex_dict["canvas"]
		root_node.add_child(body_sprite)

		var glow_sprite := Sprite2D.new()
		glow_sprite.texture = tex_dict["glow"]
		glow_sprite.material = _unshaded_mat
		root_node.add_child(glow_sprite)

		var light := PointLight2D.new()
		light.texture = ClubArtLibrary.radial_light_texture()
		light.color = light_color
		light.energy = light_energy
		light.texture_scale = light_scale
		light.height = 42.0
		light.shadow_enabled = cast_shadows
		if cast_shadows:
			light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
			light.shadow_color = Color(0.05, 0.04, 0.14, 0.36)
		root_node.add_child(light)

		if obj.type == VenueObject.Type.BAR or obj.type == VenueObject.Type.DJ:
			var occ_rect := Rect2(-Vector2(size_px) * 0.42, Vector2(size_px) * 0.84)
			_add_box_occluder(root_node, occ_rect)
		elif obj.type == VenueObject.Type.VIP:
			# VIP backrest casts shadow behind the booth
			var back_rect := Rect2(-Vector2(size_px) * 0.44, Vector2(float(size_px.x) * 0.88, 12.0))
			_add_box_occluder(root_node, back_rect)

		var staff_sprite: Sprite2D = null
		if obj.type == VenueObject.Type.BAR:
			staff_sprite = Sprite2D.new()
			staff_sprite.texture = _staff_icons.get("bartender", ClubArtLibrary.staff_texture("bartender"))
			staff_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			staff_sprite.material = _unshaded_mat
			if staff_sprite.texture != null:
				var bs := 20.0 / maxf(1.0, float(staff_sprite.texture.get_width()))
				staff_sprite.scale = Vector2(bs, bs)
			staff_sprite.position = Vector2(0.0, -4.0)
			root_node.add_child(staff_sprite)
		elif obj.type == VenueObject.Type.DJ:
			staff_sprite = Sprite2D.new()
			staff_sprite.texture = _staff_icons.get("dj", ClubArtLibrary.staff_texture("dj"))
			staff_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			staff_sprite.material = _unshaded_mat
			if staff_sprite.texture != null:
				var ds := 22.0 / maxf(1.0, float(staff_sprite.texture.get_width()))
				staff_sprite.scale = Vector2(ds, ds)
			staff_sprite.position = Vector2(0.0, -10.0)
			root_node.add_child(staff_sprite)

		_furniture_nodes[obj.id] = {
			"root": root_node,
			"type": obj.type,
			"light": light,
			"base_energy": light_energy,
			"staff": staff_sprite,
			"glow": glow_sprite,
		}


func _build_disco_lighting() -> void:
	var beam_colors := [
		Color(0.13, 0.85, 0.98, 0.34),
		Color(0.96, 0.25, 0.65, 0.32),
		Color(0.62, 0.38, 1.00, 0.28),
		Color(0.64, 0.92, 0.22, 0.24),
	]
	for i in beam_colors.size():
		var mat := ShaderMaterial.new()
		mat.shader = LIGHT_BEAM_SHADER
		mat.set_shader_parameter("beam_color", beam_colors[i])
		var beam := ColorRect.new()
		beam.material = mat
		beam.size = Vector2(120.0, 290.0)
		beam.pivot_offset = Vector2(60.0, 0.0)
		beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lighting_layer.add_child(beam)

		var spot := PointLight2D.new()
		spot.texture = ClubArtLibrary.radial_light_texture()
		var c: Color = beam_colors[i]
		spot.color = Color(c.r, c.g, c.b, 1.0)
		spot.energy = 0.75
		spot.texture_scale = 1.65
		spot.height = 30.0
		lighting_layer.add_child(spot)

		_spotlights.append({
			"beam": beam,
			"mat": mat,
			"spot": spot,
			"phase": float(i) * 1.57,
			"base_color": c,
		})

	# Rotating mirror-ball gobo light + tiny disco ball fixture
	_disco_gobo_light = PointLight2D.new()
	_disco_gobo_light.texture = ClubArtLibrary.disco_gobo_texture()
	_disco_gobo_light.color = Color("#e0f2fe")
	_disco_gobo_light.energy = 0.65
	_disco_gobo_light.texture_scale = 2.4
	_disco_gobo_light.height = 36.0
	lighting_layer.add_child(_disco_gobo_light)

	_disco_ball_sprite = Sprite2D.new()
	_disco_ball_sprite.texture = _make_disco_ball_texture()
	_disco_ball_sprite.material = _unshaded_mat
	lighting_layer.add_child(_disco_ball_sprite)


func _make_disco_ball_texture() -> ImageTexture:
	var s := 18
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := s / 2
	for y in s:
		for x in s:
			var d := Vector2(x - c, y - c).length()
			if d <= 6.5:
				var checker := ((x / 2 + y / 2) % 2 == 0)
				var col := Color("#f8fafc") if checker else Color("#67e8f9")
				if d > 5.0:
					col = col.darkened(0.35)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _layout_disco_rig(pixel_size: Vector2) -> void:
	var center := dancefloor_rect.position + dancefloor_rect.size * 0.5
	if _disco_gobo_light != null:
		_disco_gobo_light.position = center
	if _disco_ball_sprite != null:
		_disco_ball_sprite.position = Vector2(center.x, maxf(18.0, dancefloor_rect.position.y - 16.0))

	var anchors := [
		Vector2(pixel_size.x * 0.18, 6.0),
		Vector2(pixel_size.x * 0.82, 6.0),
		Vector2(pixel_size.x * 0.38, 6.0),
		Vector2(pixel_size.x * 0.62, 6.0),
	]
	for i in _spotlights.size():
		var entry := _spotlights[i]
		var beam: ColorRect = entry["beam"]
		var anchor: Vector2 = anchors[i % anchors.size()]
		beam.position = anchor - Vector2(beam.pivot_offset.x, 0.0)
		beam.size.y = pixel_size.y * 0.85
		entry["anchor"] = anchor


func _build_particles() -> void:
	var dot := ClubArtLibrary.particle_dot_texture()

	# 1. Floating club atmospheric haze / dust motes
	_haze_particles = GPUParticles2D.new()
	_haze_particles.amount = 48
	_haze_particles.lifetime = 6.0
	_haze_particles.preprocess = 2.0
	_haze_particles.texture = dot
	_haze_particles.material = _add_unshaded_mat
	var haze_mat := ParticleProcessMaterial.new()
	haze_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	haze_mat.emission_box_extents = Vector3(400.0, 240.0, 0.0)
	haze_mat.direction = Vector3(1.0, -0.35, 0.0)
	haze_mat.spread = 180.0
	haze_mat.initial_velocity_min = 4.0
	haze_mat.initial_velocity_max = 12.0
	haze_mat.gravity = Vector3.ZERO
	haze_mat.scale_min = 0.25
	haze_mat.scale_max = 0.65
	haze_mat.color_ramp = _fade_ramp(Color(0.55, 0.82, 1.0, 0.22))
	_haze_particles.process_material = haze_mat
	particles_layer.add_child(_haze_particles)

	# 2. Disco floor sparkles
	_disco_particles = GPUParticles2D.new()
	_disco_particles.amount = 34
	_disco_particles.lifetime = 2.2
	_disco_particles.preprocess = 1.0
	_disco_particles.texture = dot
	_disco_particles.material = _add_unshaded_mat
	var disco_mat := ParticleProcessMaterial.new()
	disco_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	disco_mat.emission_box_extents = Vector3(130.0, 85.0, 0.0)
	disco_mat.direction = Vector3(0.0, -1.0, 0.0)
	disco_mat.spread = 180.0
	disco_mat.initial_velocity_min = 6.0
	disco_mat.initial_velocity_max = 20.0
	disco_mat.gravity = Vector3.ZERO
	disco_mat.scale_min = 0.22
	disco_mat.scale_max = 0.55
	disco_mat.color_ramp = _disco_sparkle_ramp()
	_disco_particles.process_material = disco_mat
	particles_layer.add_child(_disco_particles)

	# 3. Payment burst pool
	for i in 6:
		var burst := GPUParticles2D.new()
		burst.amount = 10
		burst.lifetime = 0.55
		burst.one_shot = true
		burst.explosiveness = 0.92
		burst.emitting = false
		burst.texture = dot
		burst.material = _add_unshaded_mat
		var bmat := ParticleProcessMaterial.new()
		bmat.direction = Vector3(0.0, -1.0, 0.0)
		bmat.spread = 110.0
		bmat.initial_velocity_min = 24.0
		bmat.initial_velocity_max = 52.0
		bmat.gravity = Vector3(0.0, 48.0, 0.0)
		bmat.scale_min = 0.25
		bmat.scale_max = 0.5
		bmat.color_ramp = _fade_ramp(Color(1.0, 0.88, 0.35, 0.95))
		burst.process_material = bmat
		particles_layer.add_child(burst)
		_payment_burst_pool.append(burst)


func _layout_particles(pixel_size: Vector2) -> void:
	if _haze_particles != null:
		_haze_particles.position = pixel_size * 0.5
		var mat := _haze_particles.process_material as ParticleProcessMaterial
		if mat != null:
			mat.emission_box_extents = Vector3(pixel_size.x * 0.48, pixel_size.y * 0.48, 0.0)
	if _disco_particles != null:
		_disco_particles.position = dancefloor_rect.position + dancefloor_rect.size * 0.5
		var dmat := _disco_particles.process_material as ParticleProcessMaterial
		if dmat != null:
			dmat.emission_box_extents = Vector3(dancefloor_rect.size.x * 0.46, dancefloor_rect.size.y * 0.46, 0.0)


func _animate_disco_environment() -> void:
	var dj_active := false
	var sound_level := 0
	var equip_level := 0
	if config != null:
		dj_active = config.get_bool("dj_purchased") or _find_first_object(VenueObject.Type.DJ) != null
		sound_level = config.get_int("sound_system_level")
		equip_level = config.get_int("dj_equipment_level")

	var hype := 0.35 + (0.65 if dj_active else 0.0) + float(sound_level + equip_level) * 0.08
	var bpm := 1.8 + (0.7 if dj_active else 0.0) + float(sound_level) * 0.15

	if dancefloor_material != null:
		dancefloor_material.set_shader_parameter("anim_time", _anim_time)
		dancefloor_material.set_shader_parameter("intensity", clampf(0.28 + hype * 0.55, 0.28, 1.35))
		dancefloor_material.set_shader_parameter("bpm_speed", bpm)

	if _disco_gobo_light != null:
		_disco_gobo_light.rotation = _anim_time * (0.28 if dj_active else 0.12)
		_disco_gobo_light.energy = 0.42 + hype * 0.45
		var hue := fposmod(_anim_time * 0.07, 1.0)
		_disco_gobo_light.color = Color.from_hsv(hue, 0.45, 1.0)

	if _disco_ball_sprite != null:
		_disco_ball_sprite.rotation = sin(_anim_time * 1.4) * 0.12
		var shimmer := 0.92 + 0.15 * sin(_anim_time * 5.0)
		_disco_ball_sprite.scale = Vector2(shimmer, shimmer)

	if _disco_particles != null:
		_disco_particles.emitting = dj_active or (simulation != null and simulation.state.active_persons() > 0)

	var pixel_size := layout.venue_grid.pixel_size()
	for i in _spotlights.size():
		var entry := _spotlights[i]
		var beam: ColorRect = entry["beam"]
		var mat: ShaderMaterial = entry["mat"]
		var spot: PointLight2D = entry["spot"]
		var phase: float = entry["phase"]
		var base_c: Color = entry["base_color"]

		var active_beam := dj_active or i < 2
		beam.visible = active_beam
		spot.visible = active_beam
		if not active_beam:
			continue

		var sweep_speed := 0.55 + float(i) * 0.14 + (0.25 if dj_active else 0.0)
		var angle := sin(_anim_time * sweep_speed + phase) * 0.58
		beam.rotation = angle
		var alpha_scale := 0.55 + hype * 0.42
		mat.set_shader_parameter("anim_time", _anim_time)
		mat.set_shader_parameter("beam_color", Color(base_c.r, base_c.g, base_c.b, base_c.a * alpha_scale))

		var anchor: Vector2 = entry.get("anchor", Vector2(pixel_size.x * 0.5, 0.0))
		var dir := Vector2(-sin(angle), cos(angle))
		var target := anchor + dir * (pixel_size.y * 0.58)
		target.x = clampf(target.x, 32.0, pixel_size.x - 32.0)
		target.y = clampf(target.y, 32.0, pixel_size.y - 32.0)
		spot.position = target
		spot.energy = 0.45 + hype * 0.42


func _animate_furniture_staff() -> void:
	for obj_id in _furniture_nodes:
		var data: Dictionary = _furniture_nodes[obj_id]
		var light: PointLight2D = data["light"]
		var base_e: float = data["base_energy"]
		var type: int = data["type"]
		if type == VenueObject.Type.DJ:
			light.energy = base_e * (0.85 + 0.25 * absf(sin(_anim_time * 3.8)))
			var hue := fposmod(_anim_time * 0.15, 1.0)
			light.color = Color.from_hsv(hue, 0.65, 1.0)
		elif type == VenueObject.Type.TABLE:
			# Subtle candle flicker
			light.energy = base_e * (0.94 + 0.08 * sin(_anim_time * 7.0 + float(obj_id) * 2.3))

		var staff: Sprite2D = data.get("staff", null)
		if staff != null:
			if type == VenueObject.Type.DJ:
				staff.position.y = -10.0 + sin(_anim_time * 6.5) * 1.4
				staff.rotation = sin(_anim_time * 3.25) * 0.09
			elif type == VenueObject.Type.BAR:
				staff.position.x = sin(_anim_time * 0.9 + float(obj_id)) * 18.0
				staff.position.y = -4.0 + absf(sin(_anim_time * 3.0)) * -1.2


func _sync_guests(emotion_engine: EmotionEngine, alpha: float,
		seated_slots: Dictionary, segment_colors: Dictionary,
		bar_member_fn: Callable, fallback_fn: Callable,
		is_walking_fn: Callable, walk_pose_fn: Callable) -> void:
	var seen := {}
	if simulation != null:
		var cell_px := float(layout.venue_grid.cell_size_px)
		for raw_group in simulation.state.groups.values():
			var group: GuestGroup = raw_group
			if group.state == GuestGroup.State.DEPARTED or group.state == GuestGroup.State.REFUSED:
				continue
			var center := group.prev_position.lerp(group.position, alpha) if simulation.clock.running else group.position
			var venue_object := layout.find_object(group.seat_object_id)
			var seated := group.state == GuestGroup.State.SEATED and venue_object != null
			var at_bar := group.state == GuestGroup.State.STANDING_AT_BAR and venue_object != null

			var draw_members := _collect_members(group, alpha, cell_px)
			if draw_members.is_empty():
				draw_members = fallback_fn.call(group, venue_object, center, seated, at_bar, seated_slots)

			var walking: bool = is_walking_fn.call(group)
			var visual: Dictionary = {} if walking or at_bar else emotion_engine.get_group_visual(group.id)
			var override_icon := str(visual.get("icon", ""))
			var base_pose: Dictionary = visual.get("pose", {})
			var icon_cap := _icon_cap_for_object(venue_object, at_bar)
			var base_icon := 20.0
			var seg_color: Color = segment_colors.get(group.segment_id, Color(0.58, 0.74, 0.96))

			for member_data in draw_members:
				var idx := int(member_data["index"])
				var member_segment := str(member_data["segment_id"])
				var key := "%d:%d" % [group.id, idx]
				seen[key] = true
				var node_data := _get_or_create_guest_node(key, member_segment,
					group.id + idx * 7, group.special, seg_color)

				var root: Node2D = node_data["root"]
				var sprite: Sprite2D = node_data["sprite"]
				var backdrop: Sprite2D = node_data["backdrop"]
				var drink: Sprite2D = node_data["drink"]
				var halo: Sprite2D = node_data["halo"]

				var style := _guest_style(member_segment)
				var target_px := minf(base_icon * float(style["scale"]), icon_cap)
				var tex: Texture2D = _guest_icons.get(member_segment, ClubArtLibrary.guest_texture(member_segment, group.id + idx * 7))
				var tint: Color = style["tint"]
				if not override_icon.is_empty() and _emotion_icons.has(override_icon):
					tex = _emotion_icons[override_icon]
					tint = Color.WHITE
				sprite.texture = tex
				var tex_w := maxf(1.0, float(tex.get_width())) if tex != null else 24.0
				var base_scale := target_px / tex_w

				var pose: Dictionary = base_pose
				if walking:
					pose = walk_pose_fn.call(group.id, idx)
				elif at_bar or seated:
					if pose.is_empty():
						var groove := sin(_anim_time * 4.2 + float(group.id * 3 + idx))
						pose = {
							"offset": Vector2(0.0, absf(groove) * -1.1),
							"scale": Vector2(1.0, 1.0),
							"rotation": groove * 0.04,
							"alpha": 1.0,
						}

				var offset: Vector2 = pose.get("offset", Vector2.ZERO)
				var scale_vec: Vector2 = pose.get("scale", Vector2.ONE)
				var rot := float(pose.get("rotation", 0.0))
				var p_alpha := float(pose.get("alpha", 1.0))

				var pt: Vector2 = member_data["point"]
				root.position = pt + offset
				sprite.scale = Vector2(base_scale * scale_vec.x, base_scale * scale_vec.y)
				sprite.rotation = rot
				sprite.modulate = Color(tint.r, tint.g, tint.b, p_alpha)

				if backdrop != null:
					var bd_scale := (target_px * 1.15) / 24.0
					backdrop.scale = Vector2(bd_scale, bd_scale)
					backdrop.modulate.a = 0.55 * p_alpha

				drink.visible = (seated or at_bar) and override_icon.is_empty()
				if halo != null:
					halo.visible = group.special
					if group.special:
						halo.rotation = _anim_time * 1.1

	for key in _guest_nodes.keys():
		if not seen.has(key):
			var data: Dictionary = _guest_nodes[key]
			(data["root"] as Node2D).queue_free()
			_guest_nodes.erase(key)


func _collect_members(group: GuestGroup, alpha: float, cell_px: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if group.members.size() != group.size:
		return result
	for member in group.members:
		if not member.has_route():
			return []
		var point := member.prev_position.lerp(member.position, alpha) if simulation.clock.running else member.position
		result.append({
			"point": point * cell_px,
			"segment_id": member.segment_id if not member.segment_id.is_empty() else group.segment_id,
			"index": member.index,
		})
	return result


func _get_or_create_guest_node(key: String, segment_id: String, variant: int, is_special: bool,
		seg_color: Color) -> Dictionary:
	if _guest_nodes.has(key):
		return _guest_nodes[key]
	var root := Node2D.new()
	guests_layer.add_child(root)

	var backdrop := Sprite2D.new()
	backdrop.texture = ClubArtLibrary.particle_dot_texture(24)
	backdrop.material = _unshaded_mat
	backdrop.modulate = Color(0.02, 0.02, 0.06, 0.65)
	backdrop.z_index = -1
	root.add_child(backdrop)

	var sprite := Sprite2D.new()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.material = _unshaded_mat
	sprite.texture = _guest_icons.get(segment_id, ClubArtLibrary.guest_texture(segment_id, variant))
	root.add_child(sprite)

	# Small bright cocktail glass near hand when seated/at bar
	var drink := Sprite2D.new()
	drink.texture = _make_drink_icon(variant)
	drink.material = _unshaded_mat
	drink.position = Vector2(9.0, 4.0)
	drink.visible = false
	root.add_child(drink)

	# Golden shimmer ring for special VIP guests
	var halo: Sprite2D = null
	if is_special:
		halo = Sprite2D.new()
		halo.texture = ClubArtLibrary.particle_dot_texture(24)
		halo.material = _add_unshaded_mat
		halo.modulate = Color(1.0, 0.85, 0.30, 0.55)
		halo.scale = Vector2(1.35, 1.35)
		halo.z_index = -1
		root.add_child(halo)
	else:
		# Subtle segment aura on floor
		var aura := Sprite2D.new()
		aura.texture = ClubArtLibrary.particle_dot_texture(24)
		aura.material = _add_unshaded_mat
		aura.modulate = Color(seg_color.r, seg_color.g, seg_color.b, 0.16)
		aura.scale = Vector2(1.1, 1.1)
		aura.z_index = -1
		root.add_child(aura)

	var data := {
		"root": root,
		"sprite": sprite,
		"backdrop": backdrop,
		"drink": drink,
		"halo": halo,
	}
	_guest_nodes[key] = data
	return data


func _load_people_icons() -> void:
	_guest_icons.clear()
	for segment_id in GUEST_ICON_FILES:
		var path: String = GUEST_ICON_DIR + str(GUEST_ICON_FILES[segment_id])
		if ResourceLoader.exists(path):
			var texture := load(path) as Texture2D
			if texture != null:
				var style := _guest_style(str(segment_id))
				_guest_icons[segment_id] = _desaturate_texture(texture, float(style["desaturate"]))
	_emotion_icons.clear()
	for file_name in EmotionCatalog.icon_files():
		var emotion_path: String = EMOTION_ICON_DIR + file_name
		if ResourceLoader.exists(emotion_path):
			var emotion_texture := load(emotion_path) as Texture2D
			if emotion_texture != null:
				_emotion_icons[file_name] = emotion_texture
	_staff_icons.clear()
	for role in ["bartender", "dj", "waitress"]:
		var staff_path := "%sstaff_%s.svg" % [STAFF_ICON_DIR, role]
		if ResourceLoader.exists(staff_path):
			var tex := load(staff_path) as Texture2D
			if tex != null:
				_staff_icons[role] = tex


func _guest_style(segment_id: String) -> Dictionary:
	return GUEST_STYLES.get(segment_id, {"desaturate": 0.0, "tint": Color.WHITE, "scale": 1.0})


func _desaturate_texture(texture: Texture2D, amount: float) -> Texture2D:
	if amount <= 0.001:
		return texture
	var image := texture.get_image()
	if image == null:
		return texture
	if image.is_compressed():
		image.decompress()
	image.adjust_bcs(1.0, 1.0, clampf(1.0 - amount, 0.0, 1.0))
	return ImageTexture.create_from_image(image)


func _icon_cap_for_object(venue_object: VenueObject, at_bar: bool) -> float:
	if venue_object == null or not at_bar:
		return INF
	var slots := SeatingGeometry.bar_slot_positions(venue_object)
	if slots.size() < 2:
		return INF
	var min_spacing := INF
	for i in slots.size():
		min_spacing = minf(min_spacing, slots[i].distance_to(slots[(i + 1) % slots.size()]))
	return maxf(8.0, min_spacing * float(layout.venue_grid.cell_size_px) * 0.82)


func _make_drink_icon(variant: int) -> ImageTexture:
	var k := variant % 3
	if _drink_cache.has(k):
		return _drink_cache[k]
	var img := Image.create(5, 6, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cols := [Color("#22d3ee"), Color("#f472b6"), Color("#a3e635")]
	var c: Color = cols[k]
	img.set_pixel(1, 1, Color.WHITE)
	img.set_pixel(2, 1, c)
	img.set_pixel(3, 1, c)
	img.set_pixel(1, 2, c)
	img.set_pixel(2, 2, c)
	img.set_pixel(3, 2, c)
	img.set_pixel(2, 3, Color("#e2e8f0"))
	img.set_pixel(2, 4, Color("#e2e8f0"))
	var tex := ImageTexture.create_from_image(img)
	_drink_cache[k] = tex
	return tex


func _add_box_occluder(parent: Node2D, rect: Rect2) -> void:
	var occ := LightOccluder2D.new()
	var poly := OccluderPolygon2D.new()
	poly.polygon = PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])
	occ.occluder = poly
	parent.add_child(occ)


func _add_wall_sconce(pos: Vector2, bar_size: Vector2, color: Color, light_offset: Vector2) -> void:
	var tube := ColorRect.new()
	tube.size = bar_size
	tube.position = pos - bar_size * 0.5
	tube.color = color
	tube.material = _unshaded_mat
	tube.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wall_occluders.add_child(tube)

	var light := PointLight2D.new()
	light.texture = ClubArtLibrary.radial_light_texture()
	light.color = color
	light.energy = 0.75
	light.texture_scale = 1.6
	light.height = 28.0
	light.position = pos + light_offset
	wall_occluders.add_child(light)


func _find_first_object(type: int) -> VenueObject:
	if layout == null:
		return null
	for obj in layout.objects:
		if obj.type == type:
			return obj
	return null


func _fade_ramp(base: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.colors = PackedColorArray([
		Color(base.r, base.g, base.b, 0.0),
		base,
		Color(base.r, base.g, base.b, 0.0),
	])
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


func _disco_sparkle_ramp() -> GradientTexture1D:
	var g := Gradient.new()
	g.colors = PackedColorArray([
		Color(0.13, 0.85, 0.98, 0.0),
		Color(0.13, 0.85, 0.98, 0.72),
		Color(0.96, 0.25, 0.65, 0.72),
		Color(1.0, 0.88, 0.35, 0.0),
	])
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex
