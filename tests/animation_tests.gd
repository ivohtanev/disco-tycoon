extends SceneTree

## Headless checks for the animation architecture, emotion engine and
## per-person bar/table seating geometry. Run with:
##   godot --headless --path . --script res://tests/animation_tests.gd

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_easing_curves()
	_test_motion_clips()
	_test_emotion_catalog()
	_test_emotion_engine()
	_test_bar_slot_distribution()
	_test_table_slot_geometry()
	if _failures == 0:
		print("ALL ANIMATION TESTS PASSED  (%d checks)" % _checks)
		quit(0)
	else:
		print("ANIMATION TESTS FAILED: %d of %d checks" % [_failures, _checks])
		quit(1)


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("  FAIL %s" % message)


func check_eq(actual: Variant, expected: Variant, message: String) -> void:
	check(actual == expected, "%s (expected %s, got %s)" % [message, str(expected), str(actual)])


func _test_easing_curves() -> void:
	for easing_name in Easing.names():
		check(is_equal_approx(Easing.of(easing_name, 0.0), 0.0),
			"%s starts at 0" % easing_name)
		check(absf(Easing.of(easing_name, 1.0) - 1.0) < 0.001,
			"%s ends at 1" % easing_name)
		var mid := Easing.of(easing_name, 0.5)
		check(mid >= -0.2 and mid <= 1.3, "%s midpoint stays sane" % easing_name)
	check(Easing.of("ease_out_back", 0.7) > 1.0, "ease_out_back overshoots")
	check(Easing.of("ease_out_bounce", 0.5) > 0.0, "ease_out_bounce evaluates")


func _test_motion_clips() -> void:
	for clip_id in MotionLibrary.clip_ids():
		var clip := MotionLibrary.get_clip(clip_id)
		check(clip.duration > 0.0, "%s has a positive duration" % clip_id)
		var first := clip.sample(0.0)
		var middle := clip.sample(clip.duration * 0.5)
		check(middle.has("scale") and middle.has("offset") and middle.has("rotation"),
			"%s returns a full pose" % clip_id)
		check((middle["scale"] as Vector2).x > 0.0, "%s keeps a positive scale" % clip_id)
		check(first.has("alpha"), "%s pose includes alpha" % clip_id)
	var pulse := MotionLibrary.get_clip("walk_pulse")
	var low := pulse.sample(0.0)
	var high := pulse.sample(pulse.duration * 0.5)
	check((high["scale"] as Vector2).x > (low["scale"] as Vector2).x,
		"walk pulse scales up and down over the cycle")
	check((high["offset"] as Vector2).y < (low["offset"] as Vector2).y,
		"walk pulse lifts the icon")
	var bounce := MotionLibrary.get_clip("bounce")
	var bounce_mid := bounce.sample(bounce.duration * 0.5, 0.0, "ease_out_quad")
	check((bounce_mid["offset"] as Vector2).y < -1.0, "bounce lifts the icon")


func _test_emotion_catalog() -> void:
	var poor_pool := EmotionCatalog.eligible(0.0)
	var ids: Array[String] = []
	for emotion in poor_pool:
		ids.append(str(emotion["id"]))
	check(ids.has("dance") and ids.has("party"), "poor guests can dance and party")
	check(not ids.has("royal"), "royal emotion is reserved for wealthy guests")
	var vip_ids: Array[String] = []
	for emotion in EmotionCatalog.eligible(1.0):
		vip_ids.append(str(emotion["id"]))
	check(vip_ids.has("royal") and vip_ids.has("toast"), "VIP guests unlock fancy emotions")
	check(EmotionCatalog.icon_files().size() >= 7, "emotion catalog lists icon files")


func _test_emotion_engine() -> void:
	var engine := EmotionEngine.new()
	var state := SimulationState.new()
	var group := GuestGroup.new()
	group.id = 7
	group.segment_id = "medium"
	group.size = 2
	group.wealth_norm = 0.25
	group.state = GuestGroup.State.SEATED
	group.seat_kind = "table"
	group.seat_object_id = 1
	state.groups[group.id] = group

	var elapsed := 0.0
	var saw_ambient := false
	var saw_emotion_icon := false
	var saw_emotion_pose := false
	var steps := 0
	while elapsed < 25.0 and steps < 600:
		steps += 1
		engine.update(state, 0.05)
		elapsed += 0.05
		var visual := engine.get_group_visual(group.id)
		if not visual.is_empty():
			if str(visual.get("icon", "")) != "":
				saw_emotion_icon = true
			var pose: Dictionary = visual.get("pose", {})
			if not pose.is_empty():
				var scale: Vector2 = pose["scale"]
				var offset: Vector2 = pose["offset"]
				if absf(scale.x - 1.0) > 0.01 or offset.length() > 0.5 or absf(float(pose["rotation"])) > 0.001:
					saw_emotion_pose = true
			if str(visual.get("ambient", "")) != "":
				saw_ambient = true
	check(saw_ambient, "seated groups occasionally play an ambient table animation")
	check(saw_emotion_icon, "emotion burst swaps in an emotion icon")
	check(saw_emotion_pose, "emotion burst animates scale/offset")

	engine.reset()
	check(engine.active_emotion_count() == 0, "reset clears active emotions")
	check(engine.get_group_visual(group.id).is_empty(), "reset clears per-group state")

	# Ending the seated state removes the group from the scheduler.
	engine._states[group.id] = engine._make_state()
	group.state = GuestGroup.State.LEAVING
	engine.update(state, 0.05)
	check(engine.get_group_visual(group.id).is_empty(), "non-seated groups are dropped")


func _test_bar_slot_distribution() -> void:
	var config := ConfigManager.new()
	var layout := LayoutManager.new(config)
	layout.with_starting_layout()
	var sim := SimulationController.new(config, layout)
	config.set_value("base_arrival_attempt_rate", 0.0)
	var bar := layout.get_bar()
	var slots := SeatingGeometry.bar_slot_positions(bar)
	check_eq(slots.size(), bar.capacity, "bar has one perimeter slot per standing spot")
	var used_indices: Dictionary = {}
	var total_persons := 0
	for i in 4:
		var raw := config.get_segment_by_id("low")
		var group := GuestGroup.new()
		group.id = sim.state.next_group_id
		sim.state.next_group_id += 1
		group.segment_id = "low"
		group.size = 1 + i
		group.budget_per_person = 20.0
		group.wealth_norm = 0.25
		group.seat_access_point = bar.access_points[i % bar.access_points.size()]
		sim.state.groups[group.id] = group
		var result := sim.seating_manager.assign_seat(group)
		check_eq(result.get("action", ""), "bar", "group %d gets a bar spot" % group.id)
		check_eq(group.bar_slot_indices.size(), group.size,
			"every person in group %d gets an individual bar slot" % group.id)
		for slot in group.bar_slot_indices:
			check(not used_indices.has(slot), "bar slots are never shared between people")
			used_indices[slot] = true
			var point := slots[slot]
			var inside_x := point.x > float(bar.cell.x) and point.x < float(bar.cell.x + bar.footprint.x)
			var inside_y := point.y > float(bar.cell.y) and point.y < float(bar.cell.y + bar.footprint.y)
			check(not (inside_x and inside_y), "bar slots stay outside the bar footprint")
			var dx := maxf(maxf(float(bar.cell.x) - point.x, 0.0), point.x - float(bar.cell.x + bar.footprint.x))
			var dy := maxf(maxf(float(bar.cell.y) - point.y, 0.0), point.y - float(bar.cell.y + bar.footprint.y))
			var distance_to_edge := maxf(dx, dy)
			check(distance_to_edge <= SeatingGeometry.BAR_EDGE_MARGIN + 0.01,
				"bar slots sit right next to the bar edge")
		total_persons += group.size
	check_eq(used_indices.size(), total_persons, "all bar people occupy distinct slots")


func _test_table_slot_geometry() -> void:
	var table := VenueObject.new()
	table.id = 1
	table.type = VenueObject.Type.TABLE
	table.cell = Vector2i(4, 4)
	table.footprint = Vector2i(2, 2)
	for count in [1, 2, 4, 7]:
		var positions := SeatingGeometry.table_slot_positions(table, count)
		check_eq(positions.size(), count, "table gets %d slots" % count)
		var seen: Dictionary = {}
		for point in positions:
			check(not seen.has(point), "table slots are unique")
			seen[point] = true
			var inside_x := point.x > float(table.cell.x) and point.x < float(table.cell.x + table.footprint.x)
			var inside_y := point.y > float(table.cell.y) and point.y < float(table.cell.y + table.footprint.y)
			check(not (inside_x and inside_y), "table guest sits outside the table footprint")
	var vip := VenueObject.new()
	vip.id = 2
	vip.type = VenueObject.Type.VIP
	vip.cell = Vector2i(10, 4)
	vip.footprint = Vector2i(3, 2)
	var vip_slots := SeatingGeometry.table_slot_positions(vip, 14)
	check_eq(vip_slots.size(), 14, "large VIP booth seats every guest on the ellipse")
	var min_distance := INF
	for i in vip_slots.size():
		for j in range(i + 1, vip_slots.size()):
			min_distance = minf(min_distance, vip_slots[i].distance_to(vip_slots[j]))
	check(min_distance >= 0.55, "VIP table slots stay separated for large groups")
