class_name VenueCanvas
extends Control

## Pure renderer for the venue. Simulation and layout logic stay in their
## managers; this control embeds a real-time Godot 2D world (VenueWorld2D
## inside a SubViewport) for lighting, normal-mapped tiles/sprites, and
## particles, plus a crisp overlay for debug/placement/selection gizmos.

signal cell_clicked(cell: Vector2i, button: int)

const BG_COLOR := Color("#05060d")
const GRID_COLOR := Color(0.22, 0.34, 0.58, 0.32)
const BLOCKED_COLOR := Color(0.65, 0.10, 0.20, 0.36)
const ACCESS_COLOR := Color(0.35, 0.85, 1.0, 0.65)
const ENTRANCE_COLOR := Color("#4ADE80")
const ROUTE_GUEST_COLOR := Color(0.35, 0.85, 1.0, 0.32)
const POSTPROCESS_SHADER: Shader = preload("res://assets/shaders/club_postprocess.gdshader")
const VenueWorld2DScript = preload("res://scripts/ui/visuals/VenueWorld2D.gd")
const MAX_PAYMENT_POPUPS := 24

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
## Margins (left, top, right, bottom) inside this Control kept clear of HUD.
var content_padding: Vector4 = Vector4(14.0, 14.0, 14.0, 14.0)

var _segment_colors: Dictionary[String, Color] = {}
var _emotion_engine: EmotionEngine = EmotionEngine.new()
var _popup_count: int = 0
var _anim_time: float = 0.0
var _render_offset: Vector2 = Vector2.ZERO
var _render_scale: float = 1.0

var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _world: Node2D
var _overlay: Control
var _postprocess_mat: ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(480, 320)
	focus_mode = Control.FOCUS_NONE

	_postprocess_mat = ShaderMaterial.new()
	_postprocess_mat.shader = POSTPROCESS_SHADER

	_viewport_container = SubViewportContainer.new()
	_viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport_container.stretch = true
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_container.material = _postprocess_mat
	add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport_container.add_child(_viewport)

	_world = VenueWorld2DScript.new()
	_viewport.add_child(_world)

	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)


func setup(config_manager: ConfigManager, layout_manager: LayoutManager, controller: SimulationController) -> void:
	config = config_manager
	layout = layout_manager
	simulation = controller
	if _world != null:
		_world.setup(config, layout, simulation)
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
	_sync_world_frame()
	queue_redraw()


func _on_simulation_reset() -> void:
	_anim_time = 0.0
	_emotion_engine.reset()
	_sync_world_frame()
	queue_redraw()


func get_disco_light_count() -> int:
	if _world != null and _world.has_method("get_disco_light_count"):
		return int(_world.call("get_disco_light_count"))
	return 0


func _on_simulation_tick(_sim_time: float) -> void:
	_sync_world_frame()
	queue_redraw()


func _on_payment_made(group_id: int, position: Vector2, amount: float) -> void:
	if _world != null and layout != null and layout.venue_grid != null:
		_world.spawn_payment_burst(_cell_center_px(position))
	if _popup_count >= MAX_PAYMENT_POPUPS:
		return
	var point := _render_offset + _cell_center_px(position) * _render_scale
	var jitter := Vector2(float(absi(hash(group_id)) % 17) - 8.0, 0.0)
	var label := Label.new()
	label.text = "+$%.2f" % amount
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", NeonTheme.font())
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.48))
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(label)
	label.size = label.get_minimum_size()
	label.pivot_offset = label.size * 0.5
	label.position = point + jitter - label.pivot_offset + Vector2(0.0, -14.0)
	label.scale = Vector2.ZERO
	_popup_count += 1
	var tween := create_tween()
	tween.tween_property(label, "scale", Vector2(1.35, 1.35), 0.08) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.08) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(label, "position:y", label.position.y - 38.0, 0.7) \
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
	if simulation == null or simulation.clock == null:
		return
	# Keep subtle ambient lights & disco beams alive even when paused for bar placement
	var anim_delta := delta * clampf(simulation.clock.speed, 0.25, 4.0) if simulation.clock.running else delta * 0.55
	_anim_time += anim_delta
	if simulation.clock.running:
		_emotion_engine.update(simulation.state, anim_delta)
	_sync_world_frame()
	if _overlay != null:
		_overlay.queue_redraw()


func _view() -> Dictionary:
	if layout == null or layout.venue_grid == null:
		return {"scale": 1.0, "offset": Vector2.ZERO, "pixel_size": Vector2(100, 100)}
	var pixel_size := layout.venue_grid.pixel_size()
	var cell_px := float(layout.venue_grid.cell_size_px)
	var wall_pad := cell_px * 2.2
	var total_size := pixel_size + Vector2(wall_pad, wall_pad)
	var avail_w := maxf(64.0, size.x - content_padding.x - content_padding.z)
	var avail_h := maxf(64.0, size.y - content_padding.y - content_padding.w)
	var fit := minf(avail_w / total_size.x, avail_h / total_size.y)
	fit = clampf(fit, 0.1, 3.0)
	var area_origin := Vector2(content_padding.x, content_padding.y)
	var area_size := Vector2(avail_w, avail_h)
	var offset := area_origin + (area_size - pixel_size * fit) * 0.5
	return {"scale": fit, "offset": offset, "pixel_size": pixel_size}


func _sync_world_frame() -> void:
	if layout == null or layout.venue_grid == null or _world == null:
		return
	var view := _view()
	_render_offset = view["offset"]
	_render_scale = float(view["scale"])
	_world.update_camera(size, _render_offset, _render_scale)
	var seated_slots := _build_table_seat_positions()
	_world.update_frame(
		_anim_time,
		_emotion_engine,
		_alpha(),
		seated_slots,
		_segment_colors,
		Callable(self, "_bar_member_cells"),
		Callable(self, "_fallback_member_draw_data"),
		Callable(self, "_is_guest_walking"),
		Callable(self, "_walk_pose")
	)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG_COLOR)
	if _overlay != null:
		_overlay.queue_redraw()


func _draw_overlay() -> void:
	if layout == null or layout.venue_grid == null:
		return
	var view := _view()
	var scale_factor: float = view["scale"]
	var offset: Vector2 = view["offset"]
	if scale_factor <= 0.0:
		return
	_render_offset = offset
	_render_scale = scale_factor
	_world.update_camera(size, _render_offset, _render_scale)

	_overlay.draw_set_transform(offset, 0.0, Vector2(scale_factor, scale_factor))
	_draw_grid()
	_draw_routes()
	_draw_object_overlays()
	_draw_guest_overlays()
	_draw_markers()
	_draw_hover_and_selection()
	_overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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
			_overlay.draw_rect(_cell_rect(cell), BLOCKED_COLOR)
	if not show_grid and not tool.begins_with("place_"):
		return
	var grid_alpha := 0.25 if not show_grid else 0.35
	var line_col := Color(GRID_COLOR.r, GRID_COLOR.g, GRID_COLOR.b, grid_alpha)
	var lines := PackedVector2Array()
	for x in layout.venue_grid.width + 1:
		lines.append(Vector2(x * cell_size, 0))
		lines.append(Vector2(x * cell_size, layout.venue_grid.height * cell_size))
	for y in layout.venue_grid.height + 1:
		lines.append(Vector2(0, y * cell_size))
		lines.append(Vector2(layout.venue_grid.width * cell_size, y * cell_size))
	_overlay.draw_multiline(lines, line_col, 1.0)


func _draw_object_overlays() -> void:
	var font := NeonTheme.font()
	var show_access := show_debug_overlay and config.get_bool("show_access_points")
	for venue_object in layout.objects:
		var rect := _cell_rect(venue_object.cell, venue_object.footprint)
		if show_debug_overlay or venue_object.id == selected_object_id:
			var label := "%s #%d" % [venue_object.type_name(), venue_object.id]
			if venue_object.is_table() or venue_object.type == VenueObject.Type.BAR:
				label += "  %d/%d" % [venue_object.occupied_persons, venue_object.capacity]
			if minimal_labels:
				label = venue_object.type_name().to_upper()
			_overlay.draw_string(font, rect.position + Vector2(6.0, rect.size.y - 5.0), label,
				HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 10.0, 11, Color(0.88, 0.94, 1.0, 0.9))
		elif venue_object.is_table() or venue_object.type == VenueObject.Type.BAR:
			# Subtle capacity pill in player mode only when hovered
			var occ_rect := rect.grow(4.0)
			if layout.venue_grid.is_inside(hover_cell) and occ_rect.has_point(_cell_center_px(Vector2(hover_cell) + Vector2(0.5, 0.5))):
				var tag := "%s  %d/%d" % [venue_object.type_name().to_upper(), venue_object.occupied_persons, venue_object.capacity]
				_overlay.draw_string(font, rect.position + Vector2(4.0, -6.0), tag,
					HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.9, 0.96, 1.0, 0.92))
		if show_access:
			for access_point in venue_object.access_points:
				var center := _cell_center_px(Vector2(access_point) + Vector2(0.5, 0.5))
				_overlay.draw_circle(center, 2.0, ACCESS_COLOR)
		if venue_object.id == selected_object_id:
			_overlay.draw_rect(rect.grow(4.0), Color(1, 1, 1, 0.92), false, 2.0)


func _draw_guest_overlays() -> void:
	if simulation == null:
		return
	var alpha := _alpha()
	var font := NeonTheme.font()
	for raw_group in simulation.state.groups.values():
		var group: GuestGroup = raw_group
		if group.state == GuestGroup.State.DEPARTED or group.state == GuestGroup.State.REFUSED:
			continue
		var center := group.prev_position.lerp(group.position, alpha) if simulation.clock.running else group.position
		var center_px := _cell_center_px(center)
		if selected_type == "group" and selected_id == group.id:
			_overlay.draw_arc(center_px, 16.0, 0.0, TAU, 24, Color(1, 1, 1, 0.92), 2.0, true)
		if group.state == GuestGroup.State.WAITING_FOR_SEAT:
			_overlay.draw_string(font, center_px + Vector2(-12.0, -18.0), "wait",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.78, 0.42, 0.92))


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
		_overlay.draw_polyline(points, color, 1.5, true)


func _alpha() -> float:
	if simulation == null or simulation.clock == null:
		return 1.0
	if not simulation.clock.running:
		return 0.0
	return simulation.clock.progress_alpha()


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
		_overlay.draw_string(font, base + Vector2(-5, -16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)


func _draw_hover_and_selection() -> void:
	if not layout.venue_grid.is_inside(hover_cell):
		return
	var cell_size := float(layout.venue_grid.cell_size_px)
	if show_debug_overlay:
		_overlay.draw_rect(Rect2(Vector2(hover_cell) * cell_size, Vector2(cell_size, cell_size)),
			Color(1, 1, 1, 0.5), false, 1.5)
	if tool.begins_with("place_"):
		var color := Color(0.18, 0.85, 0.96, 0.30)
		match tool:
			"place_bar":
				color = Color(0.18, 0.85, 0.96, 0.32)
			"place_table":
				color = Color(0.64, 0.90, 0.20, 0.32)
			"place_vip":
				color = Color(0.96, 0.45, 0.71, 0.32)
			"place_dj":
				color = Color(0.65, 0.55, 0.98, 0.32)
		var rect := Rect2(Vector2(hover_cell) * cell_size, Vector2(pending_footprint) * cell_size)
		if placement_center:
			rect.position -= Vector2(pending_footprint) * cell_size * 0.5
		_overlay.draw_rect(rect, color)
		_overlay.draw_rect(rect, Color(0.85, 0.98, 1.0, 0.85), false, 2.0)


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
