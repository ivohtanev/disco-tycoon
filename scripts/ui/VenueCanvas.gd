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
const GUEST_ICON_FILES := {
	"poor": "guest_poor.svg",
	"low": "guest_low.svg",
	"medium": "guest_medium.svg",
	"wealthy": "guest_wealthy.svg",
	"vip_special": "guest_vip_special.svg",
}
const WAITRESS_ICON_FILE := "staff_waitress.svg"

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

var _segment_colors: Dictionary = {}
var _guest_icons: Dictionary = {}
var _waitress_icon: Texture2D = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(480, 320)
	focus_mode = Control.FOCUS_NONE
	_load_people_icons()


func _load_people_icons() -> void:
	_guest_icons.clear()
	for segment_id in GUEST_ICON_FILES:
		var path: String = GUEST_ICON_DIR + str(GUEST_ICON_FILES[segment_id])
		if ResourceLoader.exists(path):
			var texture := load(path) as Texture2D
			if texture != null:
				_guest_icons[segment_id] = texture
	var waitress_path: String = STAFF_ICON_DIR + WAITRESS_ICON_FILE
	if ResourceLoader.exists(waitress_path):
		_waitress_icon = load(waitress_path) as Texture2D


func setup(config_manager: ConfigManager, layout_manager: LayoutManager, controller: SimulationController) -> void:
	config = config_manager
	layout = layout_manager
	simulation = controller
	config.segments_changed.connect(_refresh_colors)
	config.config_reloaded.connect(_refresh_colors)
	_refresh_colors()
	queue_redraw()


func _refresh_colors() -> void:
	_segment_colors.clear()
	if config == null:
		return
	for raw_segment in config.get_segments():
		_segment_colors[str(raw_segment.get("id", ""))] = Color(str(raw_segment.get("color", "#94a3b8")))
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


func _process(_delta: float) -> void:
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
	draw_rect(Rect2(Vector2.ZERO, size), BG_COLOR)
	if layout == null or layout.venue_grid == null:
		return
	var view := _view()
	var scale_factor: float = view["scale"]
	var offset: Vector2 = view["offset"]
	var pixel_size: Vector2 = view["pixel_size"]
	if scale_factor <= 0.0:
		return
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
	for x in layout.venue_grid.width + 1:
		draw_line(Vector2(x * cell_size, 0), Vector2(x * cell_size, layout.venue_grid.height * cell_size), GRID_COLOR, 1.0)
	for y in layout.venue_grid.height + 1:
		draw_line(Vector2(0, y * cell_size), Vector2(layout.venue_grid.width * cell_size, y * cell_size), GRID_COLOR, 1.0)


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
	var font := ThemeDB.fallback_font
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
	var font := ThemeDB.fallback_font
	for raw_group in simulation.state.groups.values():
		var group: GuestGroup = raw_group
		if group.state == GuestGroup.State.DEPARTED or group.state == GuestGroup.State.REFUSED:
			continue
		var color: Color = _segment_colors.get(group.segment_id, Color(0.58, 0.64, 0.71))
		var center := group.prev_position.lerp(group.position, alpha) if simulation.clock.running else group.position
		var venue_object := layout.find_object(group.seat_object_id)
		var offsets: Array[Vector2] = []
		var seated := group.state == GuestGroup.State.SEATED and venue_object != null
		var at_bar := group.state == GuestGroup.State.STANDING_AT_BAR and venue_object != null
		if seated:
			center = venue_object.center_cells()
			var ring_radius := maxf(venue_object.footprint.x, venue_object.footprint.y) * 12.0 + 4.0
			for i in group.size:
				var angle := TAU * float(i) / float(maxi(1, group.size)) - PI * 0.5
				offsets.append(Vector2(cos(angle), sin(angle)) * ring_radius)
		elif at_bar:
			# Stand side by side on the bar side the group walked up to, so
			# several groups form a ring of people around the bar.
			var outward := center - venue_object.center_cells()
			if outward.length() < 0.01:
				outward = Vector2(0.0, 1.0)
			outward = outward.normalized()
			var tangent := Vector2(-outward.y, outward.x)
			var spacing := 20.0
			for i in group.size:
				var along := (float(i) - (float(group.size) - 1.0) * 0.5) * spacing
				offsets.append(outward * 11.0 + tangent * along)
		else:
			for i in group.size:
				var column := i % 3
				var row := i / 3
				offsets.append(Vector2((column - 1) * 19.0, row * 19.0 - 6.0))
		var icon_size := 17.0 + 5.0 * group.wealth_norm
		var fallback_radius := 4.0 + 2.5 * group.wealth_norm
		var icon_radius := icon_size * 0.5
		var guest_texture: Texture2D = _guest_icons.get(group.segment_id, null)
		var center_px := _cell_center_px(center)
		var top := 0.0
		var extent := icon_radius
		for offset in offsets:
			var point := center_px + offset
			_draw_guest_icon(guest_texture, point, icon_size, color, fallback_radius)
			top = minf(top, offset.y - icon_radius)
			extent = maxf(extent, offset.length() + icon_radius)
		if group.size > 1:
			_draw_group_badge(center_px + Vector2(0.0, top - 4.0), group.size, font)
		if selected_type == "group" and selected_id == group.id:
			draw_arc(center_px, extent + 3.0, 0.0, TAU, 28, Color(1, 1, 1, 0.9), 2.0, true)
		if group.state == GuestGroup.State.WAITING_FOR_SEAT:
			draw_string(font, center_px + Vector2(-11, -extent - 5.0), "wait", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 0.75, 0.4, 0.9))
		if group.special:
			draw_arc(center_px, extent + 2.0, 0.0, TAU, 24, Color(1, 0.9, 0.4, 0.8), 1.5, true)


func _draw_guest_icon(texture: Texture2D, point: Vector2, icon_size: float,
		fallback_color: Color, fallback_radius: float) -> void:
	if texture == null:
		draw_circle(point, fallback_radius, fallback_color)
		draw_arc(point, fallback_radius, 0.0, TAU, 14, Color(0.02, 0.02, 0.02, 0.85), 1.0, true)
		return
	draw_circle(point, icon_size * 0.48, Color(0.02, 0.02, 0.05, 0.65))
	draw_texture_rect(texture, Rect2(point - Vector2(icon_size, icon_size) * 0.5, Vector2(icon_size, icon_size)), false)


func _draw_group_badge(anchor: Vector2, size: int, font: Font) -> void:
	# A small "x3" above the cluster separates a group from a single guest.
	var label := "x%d" % size
	var font_size := 10
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var position := anchor + Vector2(-width * 0.5, 0.0)
	draw_string(font, position + Vector2(1.0, 1.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(0.0, 0.0, 0.0, 0.8))
	draw_string(font, position, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(1.0, 1.0, 1.0, 0.9))


func _draw_waitresses() -> void:
	if simulation == null:
		return
	var alpha := _alpha()
	var font := ThemeDB.fallback_font
	for raw_waitress in simulation.state.waitresses.values():
		var waitress: Waitress = raw_waitress
		var center := _cell_center_px(waitress.prev_position.lerp(waitress.position, alpha) if simulation.clock.running else waitress.position)
		var icon_size := 22.0
		var icon_rect := Rect2(center - Vector2(icon_size, icon_size) * 0.5, Vector2(icon_size, icon_size))
		draw_circle(center, icon_size * 0.55, Color(0.08, 0.14, 0.18, 0.9))
		if _waitress_icon != null:
			draw_texture_rect(_waitress_icon, icon_rect, false)
		else:
			draw_rect(icon_rect, Color(0.12, 0.2, 0.24))
		draw_arc(center, icon_size * 0.56, 0.0, TAU, 24, WAITRESS_COLOR, 1.8, true)
		draw_string(font, center + Vector2(-14, -icon_size * 0.5 - 4.0), "W%d" % waitress.id, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, WAITRESS_COLOR)
		if not waitress.carrying.is_empty():
			draw_string(font, center + Vector2(icon_size * 0.35, icon_size * 0.35), "x%d" % waitress.carrying.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.4, 1.0, 0.8))
		if selected_type == "waitress" and selected_id == waitress.id:
			draw_arc(center, icon_size * 0.72, 0.0, TAU, 24, Color(1, 1, 1, 0.9), 2.0, true)


func _draw_markers() -> void:
	if simulation == null:
		return
	var font := ThemeDB.fallback_font
	for marker in simulation.state.markers:
		var base := _cell_center_px(Vector2(marker["position"]))
		var text := str(marker["text"])
		var alpha := clampf(float(marker["ttl"]) / maxf(0.01, float(marker["max_ttl"])), 0.0, 1.0)
		if str(marker.get("style", "feedback")) == "revenue":
			# Cash popup floating up above the guest group that paid.
			var rise := 16.0 + 26.0 * (1.0 - alpha)
			var font_size := 15
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var position := base + Vector2(-width * 0.5, -12.0 - rise)
			var color := Color(1.0, 0.86, 0.38, alpha)
			draw_string_outline(font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3,
				Color(0.05, 0.04, 0.02, 0.85 * alpha))
			draw_string(font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
			continue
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
