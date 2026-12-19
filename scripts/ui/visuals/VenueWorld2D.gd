class_name VenueWorld2D
extends Node2D

## Real-time Godot 2D club world hosted inside VenueCanvas's SubViewport.
## Uses TileMapLayer, CanvasModulate, normal-mapped CanvasTextures,
## PointLight2D + LightOccluder2D shadows, GPUParticles2D, and reactive
## disco shaders to create an atmospheric 2D nightclub.

const DISCO_FLOOR_SHADER: Shader = preload("res://assets/shaders/disco_floor.gdshader")
const REACTOR_ORB_SHADER: Shader = preload("res://assets/shaders/reactor_orb.gdshader")
const REACTOR_RINGS_SHADER: Shader = preload("res://assets/shaders/reactor_rings.gdshader")
const ClubArtLibrary = preload("res://scripts/ui/visuals/ClubArtLibrary.gd")
const HD_SCALE := 0.5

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
var floor_lights_layer: Node2D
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
var _rgb_floor_lights: Array[Dictionary] = []
var _reactor_rings_sprite: ColorRect
var _reactor_rings_material: ShaderMaterial
var _disco_ball_sprite: Sprite2D
var _disco_ball_halo: Sprite2D
var _haze_particles: GPUParticles2D
var _motes_particles: GPUParticles2D
var _disco_particles: GPUParticles2D
var _payment_burst_pool: Array[GPUParticles2D] = []
var _payment_ring_pool: Array[Dictionary] = []
var _burst_cursor: int = 0
var _ring_cursor: int = 0

const ORB_COLORS := [
	{"primary": Color("#22d3ee"), "accent": Color("#f472b6")},
	{"primary": Color("#f472b6"), "accent": Color("#fbbf24")},
	{"primary": Color("#fbbf24"), "accent": Color("#22d3ee")},
]
const SEGMENT_AURA_ALPHA := {
	"poor": 0.36, "low": 0.52, "medium": 0.62, "wealthy": 0.74, "vip_special": 0.86,
}

var _layout_signature: String = ""
var _last_cell_px: int = 0
var _last_grid_size: Vector2i = Vector2i.ZERO
var _anim_time: float = 0.0
var _unshaded_mat: CanvasItemMaterial
var _add_unshaded_mat: CanvasItemMaterial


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
	ambient_modulate.color = Color(0.78, 0.80, 0.96, 1.0)
	add_child(ambient_modulate)

	floor_layer = TileMapLayer.new()
	floor_layer.z_index = -10
	floor_layer.scale = Vector2(HD_SCALE, HD_SCALE)
	floor_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(floor_layer)

	wall_layer = TileMapLayer.new()
	wall_layer.z_index = -8
	wall_layer.scale = Vector2(HD_SCALE, HD_SCALE)
	wall_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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

	floor_lights_layer = Node2D.new()
	floor_lights_layer.z_index = -5
	add_child(floor_lights_layer)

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

	if not _payment_ring_pool.is_empty():
		var ring_data := _payment_ring_pool[_ring_cursor]
		_ring_cursor = (_ring_cursor + 1) % _payment_ring_pool.size()
		var ring: Sprite2D = ring_data["sprite"]
		var old_tween: Tween = ring_data.get("tween", null)
		if old_tween != null and old_tween.is_valid():
			old_tween.kill()
		ring.visible = true
		ring.position = world_pos
		ring.rotation = float(_ring_cursor) * 0.73
		ring.scale = Vector2(0.14, 0.14)
		ring.modulate = Color(1.0, 0.86, 0.42, 0.95)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(ring, "scale", Vector2(0.72, 0.72), 0.44) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(ring, "modulate:a", 0.0, 0.44) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.chain().tween_callback(func() -> void:
			ring.visible = false
		)
		ring_data["tween"] = tw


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

	# Perimeter walls around (-1..width, -1..height).
	# (0,2) horizontal fluted wall, (1,2) vertical fluted wall, (2,2) pillar,
	# (3,2) decorated horizontal wall, (0,3) decorated vertical wall.
	for x in range(-1, grid.width + 1):
		for y in [-1, grid.height]:
			if y == grid.height and x == layout.entrance.x:
				floor_layer.set_cell(Vector2i(x, y), 0, Vector2i(3, 1))
				continue
			var is_corner := (x == -1 or x == grid.width)
			var tile := Vector2i(2, 2) if is_corner else Vector2i(3 if posmod(x, 4) == 1 else 0, 2)
			wall_layer.set_cell(Vector2i(x, y), 0, tile)
	for y in range(0, grid.height):
		for x in [-1, grid.width]:
			if x == layout.entrance.x and y == layout.entrance.y:
				continue
			var tile := Vector2i(0, 3) if posmod(y, 4) == 2 else Vector2i(1, 2)
			wall_layer.set_cell(Vector2i(x, y), 0, tile)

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
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.position = ent_center
	sprite.scale = Vector2(HD_SCALE, HD_SCALE)
	entrance_node.add_child(sprite)

	var glow := Sprite2D.new()
	glow.texture = data["glow"]
	glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	glow.position = ent_center
	glow.scale = Vector2(HD_SCALE, HD_SCALE)
	glow.material = _add_unshaded_mat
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
				light_energy = 1.35
				light_scale = 3.0
				cast_shadows = true
			VenueObject.Type.VIP:
				tex_dict = ClubArtLibrary.vip_textures(size_px)
				light_color = Color("#f472b6")
				light_energy = 1.25
				light_scale = 2.4
				cast_shadows = true
			VenueObject.Type.DJ:
				tex_dict = ClubArtLibrary.dj_textures(size_px)
				light_color = Color("#a855f7")
				light_energy = 1.55
				light_scale = 3.0
				cast_shadows = true
			_:
				tex_dict = ClubArtLibrary.table_textures(size_px)
				light_color = Color("#fbbf24")
				light_energy = 1.0
				light_scale = 1.9
		var body_sprite := Sprite2D.new()
		body_sprite.texture = tex_dict["canvas"]
		body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		body_sprite.scale = Vector2(HD_SCALE, HD_SCALE)
		root_node.add_child(body_sprite)

		var glow_sprite := Sprite2D.new()
		glow_sprite.texture = tex_dict["glow"]
		glow_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		glow_sprite.scale = Vector2(HD_SCALE, HD_SCALE)
		glow_sprite.material = _add_unshaded_mat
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
			staff_sprite.position = Vector2(0.0, -16.0)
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
	# Large, low-intensity reactor atom rings anchored to the dancefloor.
	_reactor_rings_material = ShaderMaterial.new()
	_reactor_rings_material.shader = REACTOR_RINGS_SHADER
	_reactor_rings_sprite = ColorRect.new()
	_reactor_rings_sprite.material = _reactor_rings_material
	_reactor_rings_sprite.color = Color(1.0, 1.0, 1.0, 1.0)
	_reactor_rings_sprite.size = Vector2(520.0, 360.0)
	_reactor_rings_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	floor_lights_layer.add_child(_reactor_rings_sprite)

	# Three crisp additive reactor orbs (cyan, magenta, amber) drifting over
	# the floor. Each is a small hot core with orbiting neon rings and sparks.
	var orb_size := 230.0
	for i in ORB_COLORS.size():
		var palette: Dictionary = ORB_COLORS[i]
		var mat := ShaderMaterial.new()
		mat.shader = REACTOR_ORB_SHADER
		mat.set_shader_parameter("primary_color", palette["primary"])
		mat.set_shader_parameter("accent_color", palette["accent"])
		mat.set_shader_parameter("phase", float(i) * 2.17)
		mat.set_shader_parameter("intensity", 0.72)
		mat.set_shader_parameter("pulse", 1.0)
		var orb := ColorRect.new()
		orb.material = mat
		orb.color = Color(1.0, 1.0, 1.0, 1.0)
		orb.size = Vector2(orb_size, orb_size)
		orb.pivot_offset = Vector2(orb_size, orb_size) * 0.5
		orb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		orb.position = Vector2(-orb_size * 0.5, -orb_size * 0.5)
		floor_lights_layer.add_child(orb)
		_rgb_floor_lights.append({
			"sprite": orb,
			"material": mat,
			"phase": float(i) * 2.17,
			"base_scale": 1.0,
		})

	# Hanging holographic disco ball with a soft additive halo above the DJ.
	_disco_ball_halo = Sprite2D.new()
	_disco_ball_halo.texture = ClubArtLibrary.radial_light_texture()
	_disco_ball_halo.material = _add_unshaded_mat
	_disco_ball_halo.modulate = Color(0.62, 0.78, 1.0, 0.42)
	_disco_ball_halo.scale = Vector2(0.42, 0.42)
	_disco_ball_halo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	lighting_layer.add_child(_disco_ball_halo)

	_disco_ball_sprite = Sprite2D.new()
	_disco_ball_sprite.texture = ClubArtLibrary.disco_ball_texture(56)
	_disco_ball_sprite.material = _unshaded_mat
	_disco_ball_sprite.scale = Vector2(0.52, 0.52)
	_disco_ball_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	lighting_layer.add_child(_disco_ball_sprite)


func _layout_disco_rig(pixel_size: Vector2) -> void:
	var center := dancefloor_rect.position + dancefloor_rect.size * 0.5
	if _reactor_rings_sprite != null:
		var rings_size := Vector2(dancefloor_rect.size.x * 2.15, dancefloor_rect.size.y * 2.35)
		rings_size.x = minf(rings_size.x, pixel_size.x * 0.86)
		rings_size.y = minf(rings_size.y, pixel_size.y * 0.78)
		_reactor_rings_sprite.size = rings_size
		_reactor_rings_sprite.position = center - rings_size * 0.5
		_reactor_rings_sprite.pivot_offset = rings_size * 0.5
		if _reactor_rings_material != null:
			_reactor_rings_material.set_shader_parameter("aspect", rings_size.x / maxf(1.0, rings_size.y))

	var ball_pos := Vector2(center.x, clampf(dancefloor_rect.position.y - 74.0, 26.0, pixel_size.y * 0.32))
	# Remove the now-unused top anchor table; orbs orbit the dancefloor itself.
	if _disco_ball_sprite != null:
		_disco_ball_sprite.position = ball_pos
	if _disco_ball_halo != null:
		_disco_ball_halo.position = ball_pos


func _build_particles() -> void:
	var bokeh := ClubArtLibrary.bokeh_texture(32)
	var spark := ClubArtLibrary.sparkle_texture(24)

	# 1. Floating club atmospheric haze / dust motes (soft bokeh discs).
	_haze_particles = GPUParticles2D.new()
	_haze_particles.amount = 44
	_haze_particles.lifetime = 7.0
	_haze_particles.preprocess = 2.5
	_haze_particles.texture = bokeh
	_haze_particles.material = _add_unshaded_mat
	var haze_mat := ParticleProcessMaterial.new()
	haze_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	haze_mat.emission_box_extents = Vector3(400.0, 240.0, 0.0)
	haze_mat.direction = Vector3(1.0, -0.35, 0.0)
	haze_mat.spread = 180.0
	haze_mat.initial_velocity_min = 4.0
	haze_mat.initial_velocity_max = 12.0
	haze_mat.gravity = Vector3.ZERO
	haze_mat.scale_min = 0.28
	haze_mat.scale_max = 0.78
	haze_mat.color_ramp = _fade_ramp(Color(0.58, 0.80, 1.0, 0.20))
	_haze_particles.process_material = haze_mat
	particles_layer.add_child(_haze_particles)

	# 2. Slow drifting neon bokeh motes tinted through the reactor palette.
	_motes_particles = GPUParticles2D.new()
	_motes_particles.amount = 20
	_motes_particles.lifetime = 6.5
	_motes_particles.preprocess = 2.0
	_motes_particles.texture = bokeh
	_motes_particles.material = _add_unshaded_mat
	var motes_mat := ParticleProcessMaterial.new()
	motes_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motes_mat.emission_box_extents = Vector3(430.0, 250.0, 0.0)
	motes_mat.direction = Vector3(0.6, -0.6, 0.0)
	motes_mat.spread = 110.0
	motes_mat.initial_velocity_min = 3.0
	motes_mat.initial_velocity_max = 9.0
	motes_mat.gravity = Vector3.ZERO
	motes_mat.scale_min = 0.22
	motes_mat.scale_max = 0.52
	motes_mat.color_ramp = _neon_mote_ramp()
	_motes_particles.process_material = motes_mat
	particles_layer.add_child(_motes_particles)

	# 3. Disco floor sparkles (4-point stars in the reactor palette).
	_disco_particles = GPUParticles2D.new()
	_disco_particles.amount = 36
	_disco_particles.lifetime = 2.4
	_disco_particles.preprocess = 1.0
	_disco_particles.texture = spark
	_disco_particles.material = _add_unshaded_mat
	var disco_mat := ParticleProcessMaterial.new()
	disco_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	disco_mat.emission_box_extents = Vector3(130.0, 85.0, 0.0)
	disco_mat.direction = Vector3(0.0, -1.0, 0.0)
	disco_mat.spread = 180.0
	disco_mat.initial_velocity_min = 6.0
	disco_mat.initial_velocity_max = 20.0
	disco_mat.gravity = Vector3.ZERO
	disco_mat.scale_min = 0.24
	disco_mat.scale_max = 0.60
	disco_mat.color_ramp = _disco_sparkle_ramp()
	_disco_particles.process_material = disco_mat
	particles_layer.add_child(_disco_particles)

	# 4. Payment burst pool (gold star burst + expanding ring ripple).
	for i in 6:
		var burst := GPUParticles2D.new()
		burst.amount = 16
		burst.lifetime = 0.6
		burst.one_shot = true
		burst.explosiveness = 0.94
		burst.emitting = false
		burst.texture = ClubArtLibrary.sparkle_texture(24)
		burst.material = _add_unshaded_mat
		var bmat := ParticleProcessMaterial.new()
		bmat.direction = Vector3(0.0, -1.0, 0.0)
		bmat.spread = 180.0
		bmat.initial_velocity_min = 30.0
		bmat.initial_velocity_max = 76.0
		bmat.gravity = Vector3(0.0, 46.0, 0.0)
		bmat.scale_min = 0.30
		bmat.scale_max = 0.66
		bmat.color_ramp = _fade_ramp(Color(1.0, 0.86, 0.38, 0.98))
		burst.process_material = bmat
		particles_layer.add_child(burst)
		_payment_burst_pool.append(burst)

	for i in 6:
		var ring := Sprite2D.new()
		ring.texture = ClubArtLibrary.payment_ring_texture(96)
		ring.material = _add_unshaded_mat
		ring.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		ring.visible = false
		particles_layer.add_child(ring)
		_payment_ring_pool.append({"sprite": ring, "tween": null})


func _layout_particles(pixel_size: Vector2) -> void:
	if _haze_particles != null:
		_haze_particles.position = pixel_size * 0.5
		var mat := _haze_particles.process_material as ParticleProcessMaterial
		if mat != null:
			mat.emission_box_extents = Vector3(pixel_size.x * 0.48, pixel_size.y * 0.48, 0.0)
	if _motes_particles != null:
		_motes_particles.position = pixel_size * 0.5
		var mmat := _motes_particles.process_material as ParticleProcessMaterial
		if mmat != null:
			mmat.emission_box_extents = Vector3(pixel_size.x * 0.47, pixel_size.y * 0.46, 0.0)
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
		dancefloor_material.set_shader_parameter("intensity", clampf(0.34 + hype * 0.62, 0.34, 1.45))
		dancefloor_material.set_shader_parameter("bpm_speed", bpm)

	if _reactor_rings_material != null:
		_reactor_rings_material.set_shader_parameter("anim_time", _anim_time)
		_reactor_rings_material.set_shader_parameter("intensity", clampf(0.36 + hype * 0.30, 0.36, 0.86))

	if _disco_ball_sprite != null:
		_disco_ball_sprite.rotation = sin(_anim_time * 1.4) * 0.12
		var shimmer := 0.92 + 0.10 * sin(_anim_time * 5.0)
		_disco_ball_sprite.scale = Vector2(0.52, 0.52) * shimmer
	if _disco_ball_halo != null:
		var halo_pulse := 0.90 + 0.12 * sin(_anim_time * 2.6 + 0.7)
		_disco_ball_halo.scale = Vector2(0.42, 0.42) * halo_pulse
		_disco_ball_halo.modulate = Color(0.62, 0.78, 1.0, 0.36 + 0.08 * sin(_anim_time * 2.6))

	if _disco_particles != null:
		_disco_particles.emitting = dj_active or (simulation != null and simulation.state.active_persons() > 0)

	_animate_rgb_floor_lights(layout.venue_grid.pixel_size(), hype, dj_active)


func _animate_rgb_floor_lights(pixel_size: Vector2, hype: float, dj_active: bool) -> void:
	var center := dancefloor_rect.position + dancefloor_rect.size * 0.5
	var radius := dancefloor_rect.size * 0.5
	for i in _rgb_floor_lights.size():
		var entry := _rgb_floor_lights[i]
		var orb: ColorRect = entry["sprite"]
		var mat: ShaderMaterial = entry["material"]
		var phase: float = entry["phase"]
		var speed := 0.24 + float(i) * 0.075 + (0.08 if dj_active else 0.0)
		var dir := 1.0 if i % 2 == 0 else -1.0
		var ang := _anim_time * speed * dir + phase
		var pos := center + Vector2(cos(ang) * radius.x * 0.52,
			sin(ang * 1.31 + phase * 0.7) * radius.y * 0.46)
		pos.x = clampf(pos.x, 34.0, maxf(34.0, pixel_size.x - 34.0))
		pos.y = clampf(pos.y, 34.0, maxf(34.0, pixel_size.y - 34.0))
		orb.position = pos - orb.size * 0.5
		var pulse := 0.86 + 0.14 * sin(_anim_time * (1.3 + hype * 0.7) + phase * 2.1)
		if mat != null:
			mat.set_shader_parameter("anim_time", _anim_time)
			mat.set_shader_parameter("intensity", clampf(0.52 + hype * 0.24 + (0.08 if dj_active else 0.0), 0.52, 0.98))
			mat.set_shader_parameter("pulse", pulse)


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
				var aura: Sprite2D = node_data["aura"]
				var sparkle: Sprite2D = node_data.get("sparkle", null)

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
					var bd_scale := (target_px * 1.56) / 48.0
					backdrop.scale = Vector2(bd_scale, bd_scale)
					backdrop.modulate = Color(0.015, 0.015, 0.05, 0.62 * p_alpha)

				if aura != null:
					var aura_color: Color = segment_colors.get(member_segment, seg_color)
					var aura_alpha := float(SEGMENT_AURA_ALPHA.get(member_segment, 0.5))
					var aura_scale := (target_px * 1.82) / 64.0
					var aura_pulse := 0.95 + 0.05 * sin(_anim_time * 2.6 + float(group.id + idx) * 1.7)
					aura.position = Vector2(0.0, target_px * 0.26)
					aura.scale = Vector2(aura_scale, aura_scale) * aura_pulse
					aura.modulate = Color(aura_color.r, aura_color.g, aura_color.b, aura_alpha * p_alpha)

				drink.visible = (seated or at_bar) and override_icon.is_empty()
				if drink.visible:
					var drink_scale := (target_px * 0.72) / 40.0
					drink.scale = Vector2(drink_scale, drink_scale)
					drink.position = Vector2(target_px * 0.38,
						target_px * 0.06 + sin(_anim_time * 3.2 + float(group.id + idx)) * 0.8)
					drink.modulate = Color(1.0, 1.0, 1.0, p_alpha)

				if halo != null:
					halo.visible = group.special
					if group.special:
						var halo_scale := (target_px * 2.02) / 96.0
						var halo_pulse := 1.0 + 0.05 * sin(_anim_time * 3.1 + float(group.id) * 1.3)
						halo.position = Vector2(0.0, -1.0)
						halo.scale = Vector2(halo_scale, halo_scale) * halo_pulse
						halo.rotation = _anim_time * 0.55
						halo.modulate = Color(1.0, 0.82, 0.34,
							(0.72 + 0.18 * sin(_anim_time * 3.4 + float(group.id) * 1.3)) * p_alpha)

				if sparkle != null:
					var bob := sin(_anim_time * 2.8 + float(group.id + idx) * 1.9)
					var sp_scale := (target_px * 0.58) / 32.0
					sparkle.scale = Vector2(sp_scale, sp_scale) * (0.82 + 0.18 * bob)
					sparkle.position = Vector2(target_px * 0.52, -target_px * 0.56 + bob * 1.6)
					sparkle.rotation = _anim_time * 0.6
					var sp_col := Color(1.0, 0.86, 0.42) if member_segment == "wealthy" else Color(1.0, 0.52, 0.80)
					sparkle.modulate = Color(sp_col.r, sp_col.g, sp_col.b,
						(0.70 + 0.26 * bob) * p_alpha)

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

	# Dark contact oval keeps colored emoji faces readable over bright trim.
	var backdrop := Sprite2D.new()
	backdrop.texture = ClubArtLibrary.guest_backdrop_texture(48)
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	backdrop.material = _unshaded_mat
	backdrop.modulate = Color(0.015, 0.015, 0.05, 0.62)
	backdrop.z_index = -2
	root.add_child(backdrop)

	# Segment-colored crisp neon orbit ring on the floor around each guest.
	var aura := Sprite2D.new()
	aura.texture = ClubArtLibrary.guest_aura_texture(64)
	aura.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	aura.material = _add_unshaded_mat
	aura.modulate = Color(seg_color.r, seg_color.g, seg_color.b,
		float(SEGMENT_AURA_ALPHA.get(segment_id, 0.5)))
	aura.z_index = -1
	root.add_child(aura)

	var sprite := Sprite2D.new()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.material = _unshaded_mat
	sprite.texture = _guest_icons.get(segment_id, ClubArtLibrary.guest_texture(segment_id, variant))
	root.add_child(sprite)

	# Small HD cocktail glass near hand when seated/at bar.
	var drink := Sprite2D.new()
	drink.texture = _make_drink_icon(variant)
	drink.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	drink.material = _unshaded_mat
	drink.position = Vector2(8.0, 2.0)
	drink.visible = false
	root.add_child(drink)

	# Golden rotating crown halo for special VIP guests.
	var halo: Sprite2D = null
	if is_special:
		halo = Sprite2D.new()
		halo.texture = ClubArtLibrary.vip_halo_texture(96)
		halo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		halo.material = _add_unshaded_mat
		halo.modulate = Color(1.0, 0.82, 0.34, 0.72)
		halo.position = Vector2(0.0, -1.0)
		halo.scale = Vector2(0.42, 0.42)
		halo.z_index = -1
		root.add_child(halo)

	# Twinkling additive star for wealthy and VIP guests.
	var sparkle: Sprite2D = null
	if segment_id == "wealthy" or segment_id == "vip_special":
		sparkle = Sprite2D.new()
		sparkle.texture = ClubArtLibrary.sparkle_texture(32)
		sparkle.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		sparkle.material = _add_unshaded_mat
		sparkle.modulate = Color(1.0, 0.86, 0.42, 0.8)
		sparkle.scale = Vector2(0.32, 0.32)
		root.add_child(sparkle)

	var data := {
		"root": root,
		"sprite": sprite,
		"backdrop": backdrop,
		"drink": drink,
		"halo": halo,
		"aura": aura,
		"sparkle": sparkle,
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
	return ClubArtLibrary.drink_icon_texture(variant)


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


func _neon_mote_ramp() -> GradientTexture1D:
	var g := Gradient.new()
	g.colors = PackedColorArray([
		Color(0.13, 0.83, 0.94, 0.0),
		Color(0.13, 0.83, 0.94, 0.42),
		Color(1.0, 0.33, 0.66, 0.42),
		Color(1.0, 0.78, 0.32, 0.36),
		Color(0.64, 0.90, 0.24, 0.0),
	])
	g.offsets = PackedFloat32Array([0.0, 0.22, 0.5, 0.78, 1.0])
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
