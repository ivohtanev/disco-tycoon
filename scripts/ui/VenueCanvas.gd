class_name VenueCanvas
extends Control

## Pure renderer for the venue. Simulation and layout logic stay in their
## managers; this control only draws state and forwards mouse cells.

signal cell_clicked(cell: Vector2i, button: int)

const BG_COLOR := Color(0.035, 0.035, 0.06)
const VENUE_COLOR := Color(0.055, 0.055, 0.09)
const GRID_COLOR := Color(0.1, 0.1, 0.16)
const BLOCKED_COLOR := Color(0.24, 0.07, 0.11, 0.55)
const ACCESS_COLOR := Color(0.95, 0.8, 0.3, 0.9)
const ENTRANCE_COLOR := Color(0.4, 0.95, 0.7)
const WAITRESS_COLOR := Color(0.92, 0.98, 1.0)
const ROUTE_GUEST_COLOR := Color(0.4, 0.8, 1.0, 0.22)
const ROUTE_WAITRESS_COLOR := Color(0.4, 1.0, 0.85, 0.5)

const GUEST_ICON_DIR := "res://assets/icons/people/guests/"
const STAFF_ICON_DIR := "res://assets/icons/people/staff/"
const EMOTION_ICON_DIR := "res://assets/icons/people/emotions/"
const VIGNETTE_SHADER: Shader = preload("res://assets/shaders/neon_vignette.gdshader")
const GUEST_ICON_FILES := {
	"poor": "guest_poor.svg",
	"low": "guest_low.svg",
	"medium": "guest_medium.svg",
	"wealthy": "guest_wealthy.svg",
	"vip_special": "guest_vip_special.svg",
}
const WAITRESS_ICON_FILE := "staff_waitress.svg"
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

var _segment_colors: Dictionary[String, Color] = {}
var _guest_icons: Dictionary[String, Texture2D] = {}
var _emotion_icons: Dictionary[String, Texture2D] = {}
var _waitress_icon: Texture2D = null
var _emotion_engine: EmotionEngine = EmotionEngine.new()
var _revenue_popups: Dictionary[int, RevenuePopup] = {}
var _revenue_popup_ttl: Dictionary[int, float] = {}
var _anim_time: float = 0.0
var _render_offset: Vector2 = Vector2.ZERO
var _render_scale: float = 1.0
var _vignette: ShaderMaterial
var _vignette_rect := Rect2()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(480, 320)
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_vignette = ShaderMaterial.new()
	_vignette.shader = VIGNETTE_SHADER
	material = _vignette
	_load_people_icons()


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
	var waitress_path: String = STAFF_ICON_DIR + WAITRESS_ICON_FILE
	if ResourceLoader.exists(waitress_path):
		_waitress_icon = load(waitress_path) as Texture2D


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
	_refresh_colors()
	queue_redraw()


func _on_simulation_reset() -> void:
	_anim_time = 0.0
	_emotion_engine.reset()
	_clear_revenue_popups()
	queue_redraw()


func _on_simulation_tick(_sim_time: float) -> void:
	queue_redraw()


func _step_revenue_popups(delta: float) -> void:
	if simulation == null:
		return
	var active: Dictionary[int, bool] = {}
	for marker in simulation.state.markers:
		if str(marker.get("style", "")) != "revenue":
			continue
		var group_id := int(marker.get("group_id", -1))
		active[group_id] = true
		var ttl := float(marker.get("ttl", 0.0))
		if not _revenue_popups.has(group_id):
			_revenue_popups[group_id] = RevenuePopup.new(create_tween())
			_revenue_popup_ttl[group_id] = ttl
		elif ttl > float(_revenue_popup_ttl[group_id]):
			(_revenue_popups[group_id] as RevenuePopup).restart()
			_revenue_popup_ttl[group_id] = ttl
		(_revenue_popups[group_id] as RevenuePopup).step(delta)
	for group_id in _revenue_popups.keys():
		if active.has(group_id):
			continue
		(_revenue_popups[group_id] as RevenuePopup).kill()
		_revenue_popups.erase(group_id)
		_revenue_popup_ttl.erase(group_id)


func _clear_revenue_popups() -> void:
	for popup in _revenue_popups.values():
		(popup as RevenuePopup).kill()
	_revenue_popups.clear()
	_revenue_popup_ttl.clear()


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
	_step_revenue_popups(anim_delta)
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
	_draw_grid()
	_draw_objects()
	_draw_routes()
	_draw_waitresses()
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
	var show_grid := config.get_bool("show_navigation_grid")
	var route_debug := config.get_bool("route_debug_visualization")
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


func _object_color(type: int) -> Color:
	match type:
		VenueObject.Type.BAR:
			return Color(0.22, 0.74, 0.97)
		VenueObject.Type.TABLE:
			return Color(0.64, 0.9, 0.2)
		VenueObject.Type.VIP:
			return Color(0.96, 0.45, 0.71)
		VenueObject.Type.DJ:
			return Color(0.65, 0.55, 0.98)
	return Color(0.6, 0.6, 0.6)


func _draw_objects() -> void:
	var font := NeonTheme.font()
	var show_access := config.get_bool("show_access_points")
	for venue_object in layout.objects:
		var color := _object_color(venue_object.type)
		var rect := _cell_rect(venue_object.cell, venue_object.footprint)
		draw_rect(rect, Color(color.r, color.g, color.b, 0.09))
		draw_rect(rect, color, false, 2.0)
		var label := "%s #%d" % [venue_object.type_name(), venue_object.id]
		if venue_object.is_table():
			label += "  %d/%d" % [venue_object.occupied_persons, venue_object.capacity]
		elif venue_object.type == VenueObject.Type.BAR:
			label += "  %d/%d" % [venue_object.occupied_persons, venue_object.capacity]
		if minimal_labels:
			label = venue_object.type_name().to_upper()
		draw_string(font, rect.position + Vector2(6, 18), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 10, 13, color)
		if show_access:
			for access_point in venue_object.access_points:
				var center := _cell_center_px(Vector2(access_point) + Vector2(0.5, 0.5))
				draw_circle(center, 2.5, ACCESS_COLOR)
		if venue_object.id == selected_object_id:
			draw_rect(rect.grow(4.0), Color(1, 1, 1, 0.95), false, 2.5)

	var entrance_rect := _cell_rect(layout.entrance)
	draw_rect(entrance_rect, Color(ENTRANCE_COLOR.r, ENTRANCE_COLOR.g, ENTRANCE_COLOR.b, 0.14))
	draw_rect(entrance_rect, ENTRANCE_COLOR, false, 2.0)
	draw_string(font, entrance_rect.position + Vector2(4, entrance_rect.size.y - 5), "IN", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ENTRANCE_COLOR)


func _draw_routes() -> void:
	if not config.get_bool("route_debug_visualization") or simulation == null:
		return
	for raw_group in simulation.state.groups.values():
		var group: GuestGroup = raw_group
		if group.state == GuestGroup.State.WAITING_FOR_SEAT:
			continue
		_draw_entity_route(group.path, group.path_index, group.position, ROUTE_GUEST_COLOR)
	for raw_waitress in simulation.state.waitresses.values():
		var waitress: Waitress = raw_waitress
		_draw_entity_route(waitress.path, waitress.path_index, waitress.position, ROUTE_WAITRESS_COLOR)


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
		if group.size > 1:
			_draw_group_badge(Vector2(centroid.x, top_y - icon_radius - 4.0), group.size, font)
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


func _is_waitress_walking(waitress: Waitress) -> bool:
	if waitress.state == Waitress.State.WALK_TO_TABLE \
			or waitress.state == Waitress.State.WALK_TO_BAR \
			or waitress.state == Waitress.State.DELIVER_BATCH:
		return true
	return false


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


func _draw_group_badge(anchor: Vector2, size: int, font: Font) -> void:
	# A small "x3" above the cluster separates a group from a single guest.
	var label := "x%d" % size
	var font_size := 10
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var position := anchor + Vector2(-width * 0.5, 0.0)
	draw_string_outline(font, position, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 2,
		Color(0.0, 0.0, 0.0, 0.8))
	draw_string(font, position, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(1.0, 1.0, 1.0, 0.9))


func _draw_waitresses() -> void:
	if simulation == null:
		return
	var alpha := _alpha()
	var font := NeonTheme.font()
	for raw_waitress in simulation.state.waitresses.values():
		var waitress: Waitress = raw_waitress
		var center := _cell_center_px(waitress.prev_position.lerp(waitress.position, alpha) if simulation.clock.running else waitress.position)
		var icon_size := 22.0
		var pose: Dictionary = _walk_pose(1000 + waitress.id, 0) if _is_waitress_walking(waitress) else {}
		_draw_person_icon(_waitress_icon, center, icon_size, pose, Color(0.12, 0.2, 0.24), 5.5,
			Color(0.08, 0.14, 0.18, 0.9), 0.55)
		draw_string(font, center + Vector2(-14, -icon_size * 0.5 - 4.0), "W%d" % waitress.id, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, WAITRESS_COLOR)
		if not waitress.carrying.is_empty():
			draw_string(font, center + Vector2(icon_size * 0.35, icon_size * 0.35), "x%d" % waitress.carrying.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.4, 1.0, 0.8))
		if selected_type == "waitress" and selected_id == waitress.id:
			draw_arc(center, icon_size * 0.72, 0.0, TAU, 24, Color(1, 1, 1, 0.9), 2.0, true)


func _draw_markers() -> void:
	if simulation == null:
		return
	var font := NeonTheme.font()
	for marker in simulation.state.markers:
		var base := _cell_center_px(Vector2(marker["position"]))
		var text := str(marker["text"])
		var max_ttl := maxf(0.01, float(marker["max_ttl"]))
		var ttl := clampf(float(marker["ttl"]), 0.0, max_ttl)
		if str(marker.get("style", "feedback")) == "revenue":
			# Cash popup that zooms in over the guest's head, holds, then zooms
			# out. The Tween is stepped with simulation time, not wall time.
			var group_id := int(marker.get("group_id", -1))
			var popup: RevenuePopup = _revenue_popups.get(group_id)
			var pop_scale := popup.scale if popup != null else 1.0
			var fade := popup.fade if popup != null else 1.0
			var font_size := 16
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var pop_center := base + Vector2(0.0, -20.0)
			draw_set_transform(_render_offset + pop_center * _render_scale, 0.0,
				Vector2(_render_scale * pop_scale, _render_scale * pop_scale))
			var pill := Rect2(Vector2(-width * 0.5 - 7.0, -font_size - 2.0),
				Vector2(width + 14.0, font_size + 7.0))
			draw_rect(pill, Color(0.03, 0.03, 0.06, 0.72 * fade))
			draw_rect(pill, Color(1.0, 0.86, 0.38, 0.45 * fade), false, 1.0)
			draw_string_outline(font, Vector2(-width * 0.5, 0.0), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(0.05, 0.04, 0.02, 0.9 * fade))
			draw_string(font, Vector2(-width * 0.5, 0.0), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1.0, 0.9, 0.45, fade))
			draw_set_transform(_render_offset, 0.0, Vector2(_render_scale, _render_scale))
			continue
		var alpha := ttl / max_ttl
		var color := Color(0.45, 1.0, 0.55) if text == "+" else Color(1.0, 0.4, 0.45)
		color.a = alpha
		draw_string(font, base + Vector2(-5, -14), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, color)


func _draw_hover_and_selection() -> void:
	if not layout.venue_grid.is_inside(hover_cell):
		return
	var cell_size := float(layout.venue_grid.cell_size_px)
	draw_rect(Rect2(Vector2(hover_cell) * cell_size, Vector2(cell_size, cell_size)), Color(1, 1, 1, 0.5), false, 1.5)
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
