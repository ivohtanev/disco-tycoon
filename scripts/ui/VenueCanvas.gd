class_name VenueCanvas
extends Control

## Pure renderer for the venue. Simulation and layout logic stay in their
## managers; this control only draws state and forwards mouse cells.

signal cell_clicked(cell: Vector2i, button: int)

const BG_COLOR := Color("#04050A")
const VENUE_COLOR := Color("#070912")
const GRID_COLOR := Color(0.08, 0.11, 0.20, 0.35)
const BOUNDARY_COLOR := Color("#8FD8FF")
const BLOCKED_COLOR := Color(0.55, 0.08, 0.16, 0.35)
const ACCESS_COLOR := Color(0.35, 0.85, 1.0, 0.5)
const ENTRANCE_COLOR := Color("#4ADE80")
const BAR_COLOR := Color("#2DE2E6")
const TABLE_COLOR := Color("#A3E635")
const VIP_COLOR := Color("#FF2A6D")
const DJ_COLOR := Color("#A78BFA")
const ROUTE_GUEST_COLOR := Color(0.4, 0.8, 1.0, 0.22)
const SIDES: Array[float] = [-1.0, 1.0]

const GUEST_ICON_DIR := "res://assets/icons/people/guests/"
const EMOTION_ICON_DIR := "res://assets/icons/people/emotions/"
const VIGNETTE_SHADER: Shader = preload("res://assets/shaders/neon_vignette.gdshader")
const MAX_PAYMENT_POPUPS := 24
const GUEST_ICON_FILES := {
	"poor": "guest_poor.svg",
	"low": "guest_low.svg",
	"medium": "guest_medium.svg",
	"wealthy": "guest_wealthy.svg",
	"vip_special": "guest_vip_special.svg",
}
const GUEST_STYLES := {
	"poor": {"desaturate": 1.0, "tint": Color(0.70, 0.74, 0.80), "scale": 0.80},
	"low": {"desaturate": 0.55, "tint": Color(0.88, 0.91, 0.96), "scale": 0.92},
	"medium": {"desaturate": 0.25, "tint": Color(1.0, 1.0, 1.0), "scale": 1.04},
	"wealthy": {"desaturate": 0.0, "tint": Color(1.0, 0.95, 0.72), "scale": 1.18},
	"vip_special": {"desaturate": 0.0, "tint": Color(1.0, 0.88, 0.45), "scale": 1.30},
}

var config: ConfigManager
var layout: LayoutManager
var simulation: SimulationController

var tool: String = "select"
var selected_object_id: int = -1
var selected_type: String = ""
var selected_id: int = -1
var pending_footprint: Vector2i = Vector2i(2, 2)
var hover_cell: Vector2i = Vector2i(-1, -1)
var minimal_labels: bool = false
var placement_center: bool = false
var show_debug_overlay: bool = true

var _segment_colors: Dictionary[String, Color] = {}
var _guest_icons: Dictionary[String, Texture2D] = {}
var _emotion_icons: Dictionary[String, Texture2D] = {}
var _emotion_engine: EmotionEngine = EmotionEngine.new()
var _popup_count: int = 0
var _anim_time: float = 0.0
var _render_offset: Vector2 = Vector2.ZERO
var _render_scale: float = 1.0
var _vignette: ShaderMaterial
var _vignette_rect := Rect2()
var _bar_gradient: Gradient
var _table_gradient: Gradient
var _vip_gradient: Gradient
var _dj_gradient: Gradient
var _glow_texture: GradientTexture2D
var _grain_texture: NoiseTexture2D
var _haze_texture: NoiseTexture2D
var _dither_texture: ImageTexture


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(480, 320)
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_vignette = ShaderMaterial.new()
	_vignette.shader = VIGNETTE_SHADER
	material = _vignette
	_setup_environment()
	_build_visual_resources()
	_load_people_icons()


func _build_visual_resources() -> void:
	# Cyclic gradients (first and last stop match) so the animated flow wraps
	# without a visible jump.
	_bar_gradient = _make_gradient([BAR_COLOR, Color("#7DD3FC"), DJ_COLOR, VIP_COLOR, BAR_COLOR])
	_table_gradient = _make_gradient([TABLE_COLOR, BAR_COLOR, VIP_COLOR, TABLE_COLOR])
	_vip_gradient = _make_gradient([VIP_COLOR, DJ_COLOR, Color("#F0ABFC"), VIP_COLOR])
	_dj_gradient = _make_gradient([DJ_COLOR, BAR_COLOR, TABLE_COLOR, DJ_COLOR])
	_glow_texture = _make_radial_glow()
	_grain_texture = _make_noise_texture(0.09, 4)
	_haze_texture = _make_noise_texture(0.018, 2)
	_dither_texture = _make_bayer_texture(8)


func _make_noise_texture(frequency: float, octaves: int) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	var texture := NoiseTexture2D.new()
	texture.noise = noise
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.generate_mipmaps = true
	return texture


func _make_bayer_texture(size: int) -> ImageTexture:
	var matrix := _bayer_matrix(size)
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var value := float(matrix[y][x]) / float(size * size)
			image.set_pixel(x, y, Color(value, value, value, 1.0))
	return ImageTexture.create_from_image(image)


func _bayer_matrix(size: int) -> Array:
	var matrix := [[0]]
	var n := 1
	while n < size:
		var next := []
		for y in n * 2:
			var row := []
			for x in n * 2:
				var base: int = int(matrix[y % n][x % n]) * 4
				var add := 0
				if y >= n and x < n:
					add = 3
				elif y >= n:
					add = 1
				elif x >= n:
					add = 2
				row.append(base + add)
			next.append(row)
		matrix = next
		n *= 2
	return matrix


func _make_gradient(colors: Array[Color]) -> Gradient:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray(colors)
	var offsets := PackedFloat32Array()
	for i in colors.size():
		offsets.append(float(i) / float(maxi(1, colors.size() - 1)))
	gradient.offsets = offsets
	return gradient


func _make_radial_glow() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 128
	texture.height = 128
	texture.use_hdr = true
	return texture


func _setup_environment() -> void:
	# 2D bloom: HDR 2D is enabled in project settings, so colors above 1.0
	# bloom through this environment with the canvas as the background.
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CANVAS
	environment.glow_enabled = true
	environment.glow_normalized = true
	environment.glow_intensity = 0.85
	environment.glow_strength = 1.0
	environment.glow_bloom = 0.05
	environment.glow_hdr_threshold = 1.0
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.06
	environment.adjustment_saturation = 1.08
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)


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


func setup(config_manager: ConfigManager, layout_manager: LayoutManager, controller: SimulationController) -> void:
	config = config_manager
	layout = layout_manager
	simulation = controller
	config.segments_changed.connect(_refresh_colors)
	config.config_reloaded.connect(_refresh_colors)
	if controller != null and not controller.reset_completed.is_connected(_on_simulation_reset):
		controller.reset_completed.connect(_on_simulation_reset)
	if controller != null and not controller.tick_processed.is_connected(_on_simulation_tick):
		controller.tick_processed.connect(_on_simulation_tick)
	if controller != null and controller.economy_manager != null \
			and not controller.economy_manager.payment_made.is_connected(_on_payment_made):
		controller.economy_manager.payment_made.connect(_on_payment_made)
	_refresh_colors()
	queue_redraw()


func _on_simulation_reset() -> void:
	_anim_time = 0.0
	_emotion_engine.reset()
	queue_redraw()


func _on_simulation_tick(_sim_time: float) -> void:
	queue_redraw()


func _on_payment_made(group_id: int, position: Vector2, amount: float) -> void:
	if _popup_count >= MAX_PAYMENT_POPUPS:
		return
	var point := _render_offset + _cell_center_px(position) * _render_scale
	var jitter := Vector2(float(absi(hash(group_id)) % 17) - 8.0, 0.0)
	var label := Label.new()
	label.text = "+$%.2f" % amount
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", NeonTheme.font())
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.45))
	add_child(label)
	label.size = label.get_minimum_size()
	label.pivot_offset = label.size * 0.5
	label.position = point + jitter - label.pivot_offset + Vector2(0.0, -14.0)
	label.scale = Vector2.ZERO
	_popup_count += 1
	# Pop in, settle, float up and fade - the classic floating-number feel.
	var tween := create_tween()
	tween.tween_property(label, "scale", Vector2(1.4, 1.4), 0.08) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.08) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "position:y", label.position.y - 40.0, 0.7) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.35).set_delay(0.35)
	tween.tween_callback(func() -> void:
		_popup_count -= 1
		label.queue_free()
	)


func _refresh_colors() -> void:
	_segment_colors.clear()
	if config == null:
		return
	for raw_segment in config.get_segments():
		_segment_colors[str(raw_segment.get("id", ""))] = Color.from_string(str(raw_segment.get("color", "#94a3b8")), Color("#94a3b8"))
	queue_redraw()


func set_editor_state(new_tool: String, object_id: int, footprint: Vector2i) -> void:
	tool = new_tool
	selected_object_id = object_id
	pending_footprint = footprint
	queue_redraw()


func set_selection(entity_type: String, entity_id: int) -> void:
	selected_type = entity_type
	selected_id = entity_id
	queue_redraw()


func _process(delta: float) -> void:
	if simulation == null or simulation.clock == null or not simulation.clock.running:
		return
	var anim_delta := delta * clampf(simulation.clock.speed, 0.25, 4.0)
	_anim_time += anim_delta
	_emotion_engine.update(simulation.state, anim_delta)
	queue_redraw()


func _view() -> Dictionary:
	if layout == null:
		return {"scale": 1.0, "offset": Vector2.ZERO, "pixel_size": Vector2(100, 100)}
	var pixel_size := layout.venue_grid.pixel_size()
	if size.x <= 1.0 or size.y <= 1.0:
		return {"scale": 1.0, "offset": Vector2.ZERO, "pixel_size": pixel_size}
	var fit := minf((size.x - 8.0) / pixel_size.x, (size.y - 8.0) / pixel_size.y)
	fit = clampf(fit, 0.1, 3.0)
	var offset := (size - pixel_size * fit) * 0.5
	return {"scale": fit, "offset": offset, "pixel_size": pixel_size}


func _draw() -> void:
	_update_vignette()
	draw_rect(Rect2(Vector2.ZERO, size), BG_COLOR)
	if layout == null or layout.venue_grid == null:
		return
	var view := _view()
	var scale_factor: float = view["scale"]
	var offset: Vector2 = view["offset"]
	var pixel_size: Vector2 = view["pixel_size"]
	if scale_factor <= 0.0:
		return
	_render_offset = offset
	_render_scale = scale_factor
	draw_set_transform(offset, 0.0, Vector2(scale_factor, scale_factor))
	draw_rect(Rect2(Vector2.ZERO, pixel_size), VENUE_COLOR)
	_draw_floor_texture(pixel_size)
	_draw_grid()
	_draw_dust(pixel_size)
	_draw_boundary(pixel_size)
	_draw_objects()
	_draw_routes()
	_draw_groups()
	_draw_markers()
	_draw_hover_and_selection()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _update_vignette() -> void:
	if _vignette == null:
		return
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var rect := get_global_rect()
	if rect == _vignette_rect:
		return
	_vignette_rect = rect
	_vignette.set_shader_parameter("canvas_rect", Vector4(
		rect.position.x / viewport_size.x,
		rect.position.y / viewport_size.y,
		rect.size.x / viewport_size.x,
		rect.size.y / viewport_size.y))


func _cell_rect(cell: Vector2i, footprint: Vector2i = Vector2i.ONE) -> Rect2:
	var cell_size := float(layout.venue_grid.cell_size_px)
	return Rect2(Vector2(cell) * cell_size, Vector2(footprint) * cell_size)


func _cell_center_px(position: Vector2) -> Vector2:
	return position * float(layout.venue_grid.cell_size_px)


func _draw_grid() -> void:
	var cell_size := float(layout.venue_grid.cell_size_px)
	var show_grid := show_debug_overlay and config.get_bool("show_navigation_grid")
	var route_debug := show_debug_overlay and config.get_bool("route_debug_visualization")
	if route_debug and show_grid:
		for cell in layout.venue_grid.blocked.keys():
			draw_rect(_cell_rect(cell), BLOCKED_COLOR)
	if not show_grid:
		return
	var lines := PackedVector2Array()
	for x in layout.venue_grid.width + 1:
		lines.append(Vector2(x * cell_size, 0))
		lines.append(Vector2(x * cell_size, layout.venue_grid.height * cell_size))
	for y in layout.venue_grid.height + 1:
		lines.append(Vector2(0, y * cell_size))
		lines.append(Vector2(layout.venue_grid.width * cell_size, y * cell_size))
	draw_multiline(lines, GRID_COLOR, 1.0)


func _hdr(color: Color, boost: float) -> Color:
	return Color(color.r * boost, color.g * boost, color.b * boost, color.a)


func _draw_floor_texture(pixel_size: Vector2) -> void:
	var rect := Rect2(Vector2.ZERO, pixel_size)
	if _haze_texture != null:
		draw_texture_rect(_haze_texture, rect, true, Color(0.25, 0.40, 0.85, 0.05))
	if _grain_texture != null:
		draw_texture_rect(_grain_texture, rect, true, Color(0.55, 0.70, 1.0, 0.035))
	if _dither_texture != null:
		draw_texture_rect(_dither_texture, rect, true, Color(0.3, 0.5, 1.0, 0.012))


func _draw_dust(pixel_size: Vector2) -> void:
	for i in 48:
		var base := Vector2(GuestMember.hash01(i, 11) * pixel_size.x,
			GuestMember.hash01(i, 23) * pixel_size.y)
		var drift := Vector2(sin(_anim_time * 0.3 + float(i)) * 3.0,
			cos(_anim_time * 0.21 + float(i) * 1.7) * 2.0)
		var alpha := 0.04 + 0.04 * (0.5 + 0.5 * sin(_anim_time * 0.7 + float(i)))
		draw_circle(base + drift, 0.8, Color(0.6, 0.8, 1.0, alpha))


func _draw_boundary(pixel_size: Vector2) -> void:
	var rect := Rect2(Vector2.ZERO, pixel_size)
	var glow := _hdr(BOUNDARY_COLOR, 1.8)
	draw_rect(rect.grow(5.0), Color(BOUNDARY_COLOR, 0.06), false, 10.0)
	draw_rect(rect.grow(1.5), Color(BOUNDARY_COLOR, 0.18), false, 4.0)
	draw_rect(rect, glow, false, 1.5)
	var arm := 18.0
	for corner in [Vector2.ZERO, Vector2(pixel_size.x, 0.0), Vector2(0.0, pixel_size.y), pixel_size]:
		var dir_x := 1.0 if corner.x <= 0.0 else -1.0
		var dir_y := 1.0 if corner.y <= 0.0 else -1.0
		draw_line(corner, corner + Vector2(arm * dir_x, 0.0), glow, 3.0)
		draw_line(corner, corner + Vector2(0.0, arm * dir_y), glow, 3.0)
	if _dither_texture == null:
		return
	var strip := 12.0
	var dither_tint := Color(BOUNDARY_COLOR, 0.05)
	draw_texture_rect(_dither_texture, Rect2(0.0, 0.0, pixel_size.x, strip), true, dither_tint)
	draw_texture_rect(_dither_texture, Rect2(0.0, pixel_size.y - strip, pixel_size.x, strip), true, dither_tint)
	draw_texture_rect(_dither_texture, Rect2(0.0, 0.0, strip, pixel_size.y), true, dither_tint)
	draw_texture_rect(_dither_texture, Rect2(pixel_size.x - strip, 0.0, strip, pixel_size.y), true, dither_tint)


func _draw_objects() -> void:
	var font := NeonTheme.font()
	var show_access := show_debug_overlay and config.get_bool("show_access_points")
	for venue_object in layout.objects:
		var rect := _cell_rect(venue_object.cell, venue_object.footprint)
		var gradient := _gradient_for(venue_object.type)
		var flow := _flow_speed_for(venue_object.type)
		var color := _flow_sample(gradient, 0.5, flow)
		_draw_light_pool(rect.get_center(), rect.size * 1.9, color)
		draw_rect(rect, Color(0.0, 0.0, 0.0, 0.94))
		if _grain_texture != null:
			draw_texture_rect(_grain_texture, rect, true, Color(color.r, color.g, color.b, 0.10))
		if _dither_texture != null:
			draw_texture_rect(_dither_texture, rect, true, Color(color.r, color.g, color.b, 0.05))
		var frame := _subdivide(_chamfered_points(rect, 6.0), 5)
		_draw_neon_polyline(frame, gradient, 1.0, 1.0, flow)
		_draw_marquee(frame, gradient, flow)
		match venue_object.type:
			VenueObject.Type.BAR:
				_draw_bar_interior(rect, gradient)
			VenueObject.Type.TABLE, VenueObject.Type.VIP:
				_draw_table_interior(venue_object, rect, gradient)
			VenueObject.Type.DJ:
				_draw_dj_interior(rect, gradient)
		var label := "%s #%d" % [venue_object.type_name(), venue_object.id]
		if venue_object.is_table() or venue_object.type == VenueObject.Type.BAR:
			label += "  %d/%d" % [venue_object.occupied_persons, venue_object.capacity]
		if minimal_labels:
			label = venue_object.type_name().to_upper()
		draw_string(font, rect.position + Vector2(8.0, rect.size.y - 8.0), label,
			HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 12.0, 11, Color(color, 0.85))
		if show_access:
			for access_point in venue_object.access_points:
				var center := _cell_center_px(Vector2(access_point) + Vector2(0.5, 0.5))
				draw_circle(center, 1.8, ACCESS_COLOR)
		if venue_object.id == selected_object_id:
			draw_rect(rect.grow(5.0), Color(1, 1, 1, 0.95), false, 2.0)
	_draw_entrance()


func _gradient_for(type: int) -> Gradient:
	match type:
		VenueObject.Type.BAR:
			return _bar_gradient
		VenueObject.Type.VIP:
			return _vip_gradient
		VenueObject.Type.DJ:
			return _dj_gradient
	return _table_gradient


func _flow_speed_for(type: int) -> float:
	match type:
		VenueObject.Type.BAR:
			return 0.10
		VenueObject.Type.VIP:
			return 0.07
		VenueObject.Type.DJ:
			return 0.16
	return 0.13


func _flow_sample(gradient: Gradient, t: float, speed: float) -> Color:
	return gradient.sample(fposmod(t + _anim_time * speed, 1.0))


func _subdivide(points: PackedVector2Array, steps: int) -> PackedVector2Array:
	if points.size() < 2 or steps < 1:
		return points
	var result := PackedVector2Array()
	for i in range(points.size() - 1):
		for s in steps:
			result.append(points[i].lerp(points[i + 1], float(s) / float(steps)))
	result.append(points[points.size() - 1])
	return result


func _chamfered_points(rect: Rect2, chamfer: float) -> PackedVector2Array:
	var c := minf(chamfer, minf(rect.size.x, rect.size.y) * 0.45)
	return PackedVector2Array([
		rect.position + Vector2(c, 0.0),
		Vector2(rect.end.x - c, rect.position.y),
		Vector2(rect.end.x, rect.position.y + c),
		Vector2(rect.end.x, rect.end.y - c),
		Vector2(rect.end.x - c, rect.end.y),
		Vector2(rect.position.x + c, rect.end.y),
		Vector2(rect.position.x, rect.end.y - c),
		Vector2(rect.position.x, rect.position.y + c),
		rect.position + Vector2(c, 0.0),
	])


func _draw_neon_polyline(points: PackedVector2Array, gradient: Gradient, gain: float = 1.0,
		width_scale: float = 1.0, flow_speed: float = 0.12) -> void:
	if points.size() < 2:
		return
	var bath := PackedColorArray()
	var halo := PackedColorArray()
	var core := PackedColorArray()
	for i in points.size():
		var t := float(i) / float(points.size() - 1)
		var color := _flow_sample(gradient, t, flow_speed)
		var shimmer := 0.92 + 0.08 * sin(_anim_time * 1.2 + t * 18.0)
		bath.append(Color(color.r, color.g, color.b, 0.05 * gain * shimmer))
		halo.append(Color(color.r * 0.7, color.g * 0.7, color.b * 0.7, 0.30 * gain * shimmer))
		core.append(_hdr(color, 3.2 * gain))
	draw_polyline_colors(points, bath, 9.0 * width_scale, true)
	draw_polyline_colors(points, halo, 4.0 * width_scale, true)
	draw_polyline_colors(points, core, 1.4 * width_scale, true)


func _draw_marquee(points: PackedVector2Array, gradient: Gradient, flow_speed: float,
		width: float = 2.0) -> void:
	if points.size() < 2:
		return
	var dash_points := PackedVector2Array()
	var dash_colors := PackedColorArray()
	var phase := int(floor(_anim_time * 6.0))
	for i in range(points.size() - 1):
		if (i + phase) % 4 != 0:
			continue
		var t := float(i) / float(points.size() - 1)
		var color := _flow_sample(gradient, t, flow_speed)
		dash_points.append(points[i])
		dash_points.append(points[i + 1])
		dash_colors.append(_hdr(color, 2.4))
	if dash_points.size() >= 2:
		draw_multiline_colors(dash_points, dash_colors, width, true)


func _draw_light_pool(center: Vector2, size: Vector2, color: Color) -> void:
	if _glow_texture == null:
		return
	draw_texture_rect(_glow_texture, Rect2(center - size * 0.5, size), false,
		Color(color.r, color.g, color.b, 0.13))


func _draw_bar_interior(rect: Rect2, gradient: Gradient) -> void:
	var speed := _flow_speed_for(VenueObject.Type.BAR)
	var inner := _chamfered_points(rect.grow(-5.0), 4.0)
	_draw_neon_polyline(_subdivide(inner, 4), gradient, 0.45, 0.45, speed)
	var shelf_y := rect.position.y + 9.0
	var counter_y := rect.position.y + rect.size.y * 0.55
	draw_rect(Rect2(Vector2(rect.position.x + 7.0, shelf_y),
		Vector2(rect.size.x - 14.0, counter_y - shelf_y - 2.0)), Color(0.02, 0.03, 0.06, 0.85))
	for i in 11:
		var t := float(i) / 10.0
		var x := lerpf(rect.position.x + 8.0, rect.end.x - 8.0, t)
		var height := 5.0 + 5.0 * absf(sin(float(i) * 1.7))
		var color := _flow_sample(gradient, t, speed)
		draw_rect(Rect2(Vector2(x - 1.2, shelf_y + 10.0 - height), Vector2(2.4, height)),
			Color(color, 0.85))
		draw_circle(Vector2(x, shelf_y + 11.0), 0.8, Color(1, 1, 1, 0.35))
	_draw_neon_polyline(_subdivide(PackedVector2Array([
		Vector2(rect.position.x + 5.0, counter_y),
		Vector2(rect.end.x - 5.0, counter_y)]), 6), gradient, 0.9, 1.6, speed)
	for i in 3:
		var y := counter_y + 4.0 + float(i) * 3.0
		draw_line(Vector2(rect.position.x + 8.0, y), Vector2(rect.end.x - 8.0, y),
			Color(_flow_sample(gradient, float(i) / 2.0, speed), 0.25), 1.0)
	for i in 5:
		var t := float(i) / 4.0
		var x := lerpf(rect.position.x + 16.0, rect.end.x - 16.0, t)
		draw_line(Vector2(x, counter_y), Vector2(x, counter_y - 5.0), Color(1, 1, 1, 0.6), 1.2)
		draw_circle(Vector2(x, counter_y - 6.0), 1.0, Color(1, 1, 1, 0.7))


func _draw_table_interior(venue_object: VenueObject, rect: Rect2, gradient: Gradient) -> void:
	var speed := _flow_speed_for(venue_object.type)
	var vip := venue_object.type == VenueObject.Type.VIP
	_draw_neon_polyline(_subdivide(_chamfered_points(rect.grow(-7.0), 5.0), 4),
		gradient, 0.55, 0.5, speed)
	var surface := rect.grow(-12.0)
	if surface.size.x > 8.0 and surface.size.y > 8.0:
		for i in 3:
			var inset := float(i) * 4.0
			var frame := surface.grow(-inset)
			if frame.size.x <= 4.0 or frame.size.y <= 4.0:
				break
			_draw_neon_polyline(_chamfered_points(frame, 3.0), gradient, 0.22, 0.25, speed)
		draw_line(surface.position, surface.end,
			Color(_flow_sample(gradient, 0.2, speed), 0.35), 1.0)
		draw_line(Vector2(surface.end.x, surface.position.y),
			Vector2(surface.position.x, surface.end.y),
			Color(_flow_sample(gradient, 0.7, speed), 0.35), 1.0)
		for i in 5:
			var point := surface.position + Vector2(
				GuestMember.hash01(venue_object.id, i) * surface.size.x,
				GuestMember.hash01(venue_object.id, i + 20) * surface.size.y)
			var twinkle := 0.3 + 0.7 * absf(sin(_anim_time * 1.4 + float(i)))
			draw_circle(point, 0.8, Color(1, 1, 1, 0.3 * twinkle))
	var bracket := 8.0
	var bracket_rect := rect.grow(-3.0)
	for corner in [bracket_rect.position, Vector2(bracket_rect.end.x, bracket_rect.position.y),
			Vector2(bracket_rect.position.x, bracket_rect.end.y), bracket_rect.end]:
		var dir_x := 1.0 if corner.x == bracket_rect.position.x else -1.0
		var dir_y := 1.0 if corner.y == bracket_rect.position.y else -1.0
		var color := _flow_sample(gradient, 0.6, speed)
		draw_line(corner, corner + Vector2(bracket * dir_x, 0.0), Color(color, 0.8), 1.0)
		draw_line(corner, corner + Vector2(0.0, bracket * dir_y), Color(color, 0.8), 1.0)
	if not vip:
		return
	# VIP booth: backrest with slats, side arms and a small low table.
	var back_y := rect.position.y + 12.0
	var back_from := Vector2(rect.position.x + 10.0, back_y)
	var back_to := Vector2(rect.end.x - 10.0, back_y)
	_draw_neon_polyline(_subdivide(PackedVector2Array([back_from, back_to]), 6),
		gradient, 0.75, 1.1, speed)
	for i in 6:
		var t := float(i) / 5.0
		var x := lerpf(back_from.x + 3.0, back_to.x - 3.0, t)
		draw_line(Vector2(x, back_y), Vector2(x, back_y + 5.0), Color(_flow_sample(gradient, t, speed), 0.5), 1.0)
	for side in SIDES:
		var x := rect.get_center().x + side * (rect.size.x * 0.5 - 9.0)
		draw_line(Vector2(x, back_y), Vector2(x, rect.end.y - 10.0),
			Color(_flow_sample(gradient, 0.4, speed), 0.5), 1.5)
	var low_table := Rect2(Vector2(rect.get_center().x - rect.size.x * 0.18, rect.end.y - 16.0),
		Vector2(rect.size.x * 0.36, 8.0))
	_draw_neon_polyline(_subdivide(_chamfered_points(low_table, 2.0), 3),
		gradient, 0.6, 0.45, speed)


func _draw_dj_interior(rect: Rect2, gradient: Gradient) -> void:
	var speed := _flow_speed_for(VenueObject.Type.DJ)
	var inner := rect.grow(-8.0)
	var bars := 7
	var gap := inner.size.x / float(bars)
	for i in bars:
		var level := 0.25 + 0.75 * absf(sin(_anim_time * 2.2 + float(i) * 0.8))
		var height := inner.size.y * 0.6 * level
		var x := inner.position.x + gap * (float(i) + 0.5)
		draw_line(Vector2(x, inner.end.y - 4.0), Vector2(x, inner.end.y - 4.0 - height),
			Color(_flow_sample(gradient, float(i) / float(bars - 1), speed), 0.9), 3.0)
	_draw_neon_polyline(_subdivide(PackedVector2Array([
		Vector2(inner.position.x, inner.end.y),
		Vector2(inner.end.x, inner.end.y)]), 5), gradient, 0.8, 0.6, speed)
	for side in SIDES:
		var center := Vector2(rect.get_center().x + side * inner.size.x * 0.42, inner.end.y - 10.0)
		var stack := Rect2(center - Vector2(4.0, 9.0), Vector2(8.0, 18.0))
		draw_rect(stack, Color(0.0, 0.0, 0.0, 0.8))
		var color := _flow_sample(gradient, 0.25, speed)
		draw_rect(stack, Color(color, 0.5), false, 1.0)
		draw_circle(center, 2.6, Color(color, 0.45))
		draw_circle(center, 1.2, Color(1, 1, 1, 0.5))


func _draw_entrance() -> void:
	var rect := _cell_rect(layout.entrance)
	var center := rect.get_center()
	draw_rect(rect, Color(ENTRANCE_COLOR, 0.08))
	draw_rect(rect, Color(ENTRANCE_COLOR, 0.45), false, 1.0)
	for i in 2:
		var x := center.x - 4.0 + float(i) * 6.0
		draw_polyline(PackedVector2Array([
			Vector2(x - 3.0, center.y - 6.0),
			Vector2(x + 3.0, center.y),
			Vector2(x - 3.0, center.y + 6.0),
		]), ENTRANCE_COLOR, 1.5, true)


func _draw_routes() -> void:
	if not show_debug_overlay or not config.get_bool("route_debug_visualization") or simulation == null:
		return
	for raw_group in simulation.state.groups.values():
		var group: GuestGroup = raw_group
		if group.state == GuestGroup.State.WAITING_FOR_SEAT:
			continue
		_draw_entity_route(group.path, group.path_index, group.position, ROUTE_GUEST_COLOR)


func _draw_entity_route(path: Array[Vector2i], path_index: int, current_position: Vector2, color: Color) -> void:
	if path.is_empty() or path_index >= path.size():
		return
	var points := PackedVector2Array()
	points.append(_cell_center_px(current_position))
	for i in range(path_index, path.size()):
		points.append(_cell_center_px(Vector2(path[i]) + Vector2(0.5, 0.5)))
	if points.size() >= 2:
		draw_polyline(points, color, 1.5, true)


func _alpha() -> float:
	if simulation == null or simulation.clock == null:
		return 1.0
	if not simulation.clock.running:
		return 0.0
	return simulation.clock.progress_alpha()


func _draw_groups() -> void:
	if simulation == null:
		return
	var alpha := _alpha()
	var font := NeonTheme.font()
	var seated_slots := _build_table_seat_positions()
	for raw_group in simulation.state.groups.values():
		var group: GuestGroup = raw_group
		if group.state == GuestGroup.State.DEPARTED or group.state == GuestGroup.State.REFUSED:
			continue
		var color: Color = _segment_colors.get(group.segment_id, Color(0.58, 0.64, 0.71))
		var center := group.prev_position.lerp(group.position, alpha) if simulation.clock.running else group.position
		var venue_object := layout.find_object(group.seat_object_id)
		var seated := group.state == GuestGroup.State.SEATED and venue_object != null
		var at_bar := group.state == GuestGroup.State.STANDING_AT_BAR and venue_object != null
		var draw_members := _member_draw_data(group, alpha)
		if draw_members.is_empty():
			draw_members = _fallback_member_draw_data(group, venue_object, center, seated, at_bar, seated_slots)
		var base_icon := 18.0
		var icon_cap := _icon_cap_for_object(venue_object, at_bar)
		var fallback_radius := 4.0 + 2.5 * group.wealth_norm
		var max_icon := 0.0
		for member_data in draw_members:
			var member_style := _guest_style(str(member_data["segment_id"]))
			max_icon = maxf(max_icon, minf(base_icon * float(member_style["scale"]), icon_cap))
		var icon_radius := max_icon * 0.5
		var walking := _is_guest_walking(group)
		var visual: Dictionary = {} if walking or at_bar else _emotion_engine.get_group_visual(group.id)
		var override_icon := str(visual.get("icon", ""))
		var base_pose: Dictionary = visual.get("pose", {})
		var centroid := Vector2.ZERO
		for member_data in draw_members:
			var member_point: Vector2 = member_data["point"]
			centroid += member_point
		centroid /= maxf(1.0, float(draw_members.size()))
		var top_y := INF
		var extent := icon_radius
		for member_data in draw_members:
			var member_point: Vector2 = member_data["point"]
			top_y = minf(top_y, member_point.y)
			extent = maxf(extent, member_point.distance_to(centroid) + icon_radius)
		for member_data in draw_members:
			var member_point: Vector2 = member_data["point"]
			var member_segment := str(member_data["segment_id"])
			var member_style := _guest_style(member_segment)
			var member_icon := minf(base_icon * float(member_style["scale"]), icon_cap)
			var texture: Texture2D = _guest_icons.get(member_segment, null)
			var tint: Color = member_style["tint"]
			if not override_icon.is_empty() and _emotion_icons.has(override_icon):
				texture = _emotion_icons[override_icon]
				tint = Color.WHITE
			var pose: Dictionary = base_pose
			if walking:
				pose = _walk_pose(group.id, int(member_data["index"]))
			_draw_person_icon(texture, member_point, member_icon, pose, color,
				fallback_radius, Color(0.02, 0.02, 0.05, 0.65), 0.48, tint)
		if selected_type == "group" and selected_id == group.id:
			draw_arc(centroid, extent + 3.0, 0.0, TAU, 28, Color(1, 1, 1, 0.9), 2.0, true)
		if group.state == GuestGroup.State.WAITING_FOR_SEAT:
			draw_string(font, Vector2(centroid.x - 11.0, top_y - icon_radius - 5.0), "wait",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 0.75, 0.4, 0.9))
		if group.special:
			draw_arc(centroid, extent + 2.0, 0.0, TAU, 24, Color(1, 0.9, 0.4, 0.8), 1.5, true)


func _member_draw_data(group: GuestGroup, alpha: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if group.members.size() != group.size:
		return result
	for member in group.members:
		if not member.has_route():
			return []
		var point := member.prev_position.lerp(member.position, alpha) if simulation.clock.running else member.position
		result.append({
			"point": _cell_center_px(point),
			"segment_id": member.segment_id if not member.segment_id.is_empty() else group.segment_id,
			"index": member.index,
		})
	return result


func _fallback_member_draw_data(group: GuestGroup, venue_object: VenueObject, center: Vector2,
		seated: bool, at_bar: bool, seated_slots: Dictionary) -> Array[Dictionary]:
	var points: Array[Vector2] = []
	if seated and venue_object != null:
		var key := "%d:%d" % [venue_object.id, group.id]
		if seated_slots.has(key):
			for cell_position in seated_slots[key]:
				points.append(_cell_center_px(cell_position))
		else:
			for cell_position in SeatingGeometry.table_slot_positions(venue_object, group.size):
				points.append(_cell_center_px(cell_position))
	elif at_bar and venue_object != null:
		for cell_position in _bar_member_cells(group, venue_object):
			points.append(_cell_center_px(cell_position))
	else:
		var center_px := _cell_center_px(center)
		for offset in SeatingGeometry.formation_offsets(group.size, 19.0, -6.0):
			points.append(center_px + offset)
	var result: Array[Dictionary] = []
	for i in points.size():
		result.append({
			"point": points[i],
			"segment_id": group.member_segment_id(i),
			"index": i,
		})
	return result


func _bar_member_cells(group: GuestGroup, bar: VenueObject) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var slots := SeatingGeometry.bar_slot_positions(bar)
	if slots.is_empty():
		return result
	if group.bar_slot_indices.size() == group.size:
		for slot_index in group.bar_slot_indices:
			result.append(slots[posmod(int(slot_index), slots.size())])
		return result
	var anchor := SeatingGeometry.nearest_bar_slot_index(bar, group.position, slots)
	if anchor < 0:
		anchor = 0
	for i in group.size:
		result.append(slots[(anchor + i) % slots.size()])
	return result


func _build_table_seat_positions() -> Dictionary:
	var result: Dictionary = {}
	if simulation == null:
		return result
	var table_groups: Dictionary = {}
	for raw_group in simulation.state.groups.values():
		var group: GuestGroup = raw_group
		if group.state != GuestGroup.State.SEATED:
			continue
		var venue_object := layout.find_object(group.seat_object_id)
		if venue_object == null or not venue_object.is_table():
			continue
		(table_groups.get_or_add(venue_object.id, []) as Array).append(group)
	for object_id in table_groups:
		var venue_object := layout.find_object(int(object_id))
		var groups: Array = table_groups[object_id]
		groups.sort_custom(func(a: GuestGroup, b: GuestGroup) -> bool: return a.id < b.id)
		var total_persons := 0
		for raw_group in groups:
			total_persons += (raw_group as GuestGroup).size
		var slots := SeatingGeometry.table_slot_positions(venue_object, total_persons)
		if slots.is_empty():
			continue
		var cursor := 0
		for raw_group in groups:
			var group: GuestGroup = raw_group
			var positions: Array[Vector2] = []
			for i in group.size:
				positions.append(slots[(cursor + i) % slots.size()])
			result["%d:%d" % [venue_object.id, group.id]] = positions
			cursor += group.size
	return result


func _is_guest_walking(group: GuestGroup) -> bool:
	return group.state == GuestGroup.State.WALKING_IN \
		or group.state == GuestGroup.State.WALKING_TO_SEAT \
		or group.state == GuestGroup.State.LEAVING


func _walk_pose(entity_id: int, member_index: int) -> Dictionary:
	var clip := MotionLibrary.get_clip("walk_pulse")
	var phase := float((entity_id * 37 + member_index * 19) % 100) / 100.0
	return clip.sample(_anim_time, phase)


func _icon_cap_for_object(venue_object: VenueObject, at_bar: bool) -> float:
	if venue_object == null or not at_bar:
		return INF
	var slots := SeatingGeometry.bar_slot_positions(venue_object)
	if slots.size() < 2:
		return INF
	var min_spacing := INF
	for i in slots.size():
		min_spacing = minf(min_spacing, slots[i].distance_to(slots[(i + 1) % slots.size()]))
	return maxf(6.0, min_spacing * float(layout.venue_grid.cell_size_px) * 0.78)


func _draw_person_icon(texture: Texture2D, point: Vector2, base_size: float, pose: Dictionary,
		fallback_color: Color, fallback_radius: float, backdrop_color: Color, backdrop_scale: float,
		modulate: Color = Color.WHITE) -> void:
	var scale_vec: Vector2 = pose.get("scale", Vector2.ONE)
	if scale_vec.x <= 0.001 or scale_vec.y <= 0.001:
		return
	var offset: Vector2 = pose.get("offset", Vector2.ZERO)
	var rotation := float(pose.get("rotation", 0.0))
	var alpha := float(pose.get("alpha", 1.0)) * modulate.a
	var screen_center := _render_offset + (point + offset) * _render_scale
	draw_set_transform(screen_center, rotation,
		Vector2(_render_scale * scale_vec.x, _render_scale * scale_vec.y))
	if texture != null:
		draw_circle(Vector2.ZERO, base_size * backdrop_scale, Color(backdrop_color, backdrop_color.a * alpha))
		draw_texture_rect(texture, Rect2(-Vector2(base_size, base_size) * 0.5, Vector2(base_size, base_size)),
			false, Color(modulate, alpha))
	else:
		draw_circle(Vector2.ZERO, fallback_radius, Color(fallback_color, fallback_color.a * alpha))
		draw_arc(Vector2.ZERO, fallback_radius, 0.0, TAU, 14,
			Color(0.02, 0.02, 0.02, 0.85 * alpha), 1.0, true)
	draw_set_transform(_render_offset, 0.0, Vector2(_render_scale, _render_scale))


func _draw_markers() -> void:
	if simulation == null:
		return
	var font := NeonTheme.font()
	for marker in simulation.state.markers:
		var base := _cell_center_px(Vector2(marker["position"]))
		var text := str(marker["text"])
		var max_ttl := maxf(0.01, float(marker["max_ttl"]))
		var ttl := clampf(float(marker["ttl"]), 0.0, max_ttl)
		var alpha := ttl / max_ttl
		var color := Color(0.45, 1.0, 0.55) if text == "+" else Color(1.0, 0.4, 0.45)
		color.a = alpha
		draw_string(font, base + Vector2(-5, -14), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, color)


func _draw_hover_and_selection() -> void:
	if not layout.venue_grid.is_inside(hover_cell):
		return
	var cell_size := float(layout.venue_grid.cell_size_px)
	if show_debug_overlay:
		draw_rect(Rect2(Vector2(hover_cell) * cell_size, Vector2(cell_size, cell_size)),
			Color(1, 1, 1, 0.5), false, 1.5)
	if tool.begins_with("place_"):
		var color := Color(1, 1, 1, 0.22)
		match tool:
			"place_bar":
				color = Color(0.22, 0.74, 0.97, 0.25)
			"place_table":
				color = Color(0.64, 0.9, 0.2, 0.25)
			"place_vip":
				color = Color(0.96, 0.45, 0.71, 0.25)
			"place_dj":
				color = Color(0.65, 0.55, 0.98, 0.25)
		var rect := Rect2(Vector2(hover_cell) * cell_size, Vector2(pending_footprint) * cell_size)
		if placement_center:
			rect.position -= Vector2(pending_footprint) * cell_size * 0.5
		draw_rect(rect, color)
		draw_rect(rect, Color(1, 1, 1, 0.7), false, 1.5)


func _mouse_to_cell(mouse_position: Vector2) -> Vector2i:
	var view := _view()
	var scale_factor: float = view["scale"]
	var offset: Vector2 = view["offset"]
	if scale_factor <= 0.0:
		return Vector2i(-1, -1)
	var local := (mouse_position - offset) / scale_factor
	return layout.venue_grid.pixel_to_cell(local)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var cell := _mouse_to_cell((event as InputEventMouseMotion).position)
		if cell != hover_cell:
			hover_cell = cell
			queue_redraw()
		return
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if not mouse_event.pressed:
			return
		var cell := _mouse_to_cell(mouse_event.position)
		if not layout.venue_grid.is_inside(cell):
			return
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			cell_clicked.emit(cell, 1)
		elif mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			cell_clicked.emit(cell, 2)
		accept_event()
