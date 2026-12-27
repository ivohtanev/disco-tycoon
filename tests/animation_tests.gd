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
	_test_mixed_group_members()
	_test_member_paths_to_bar()
	_test_member_paths_to_shared_table()
	_test_disco_lights()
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


func check_approx(actual: float, expected: float, epsilon: float, message: String) -> void:
	check(absf(actual - expected) <= epsilon,
		"%s (expected %.4f +/- %.4f, got %.4f)" % [message, expected, epsilon, actual])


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


func _make_test_group(sim: SimulationController, segment_id: String, size: int) -> GuestGroup:
	var config := sim.config
	var raw := config.get_segment_by_id(segment_id)
	var segment := GuestSegment.from_dict(raw)
	var group := GuestGroup.new()
	group.id = sim.state.next_group_id
	sim.state.next_group_id += 1
	group.segment_id = segment.id
	group.size = size
	group.budget_per_person = segment.budget_mean
	group.remaining_budget = segment.budget_mean * size
	group.preferences = {"bar": segment.bar_pref, "table": segment.table_pref, "vip": segment.vip_pref}
	group.wealth_norm = 0.3
	group.patience_total = 300.0
	group.patience_remaining = 300.0
	group.stay_total = 300.0
	group.stay_remaining = 300.0
	group.position = Vector2(sim.layout.entrance)
	group.prev_position = group.position
	group.state = GuestGroup.State.WALKING_IN
	sim.state.groups[group.id] = group
	return group


func _test_mixed_group_members() -> void:
	var config := ConfigManager.new()
	var generator := GuestGenerator.new(config, SimulationRng.new(config.get_int("random_seed")))
	var state := SimulationState.new()
	var segment := generator.get_segment("medium")
	check(segment != null, "the medium segment exists")
	var mixed := false
	for _i in 30:
		var group := generator.build_group(state, segment, {})
		check_eq(group.members.size(), group.size, "every group member is represented")
		for member in group.members:
			check(not member.segment_id.is_empty(), "each member has a people type")
			if member.segment_id != group.segment_id:
				mixed = true
	check(mixed, "a group can mix different types of people")


func _test_member_paths_to_bar() -> void:
	var config := ConfigManager.new()
	config.set_value("base_arrival_attempt_rate", 0.0)
	var layout := LayoutManager.new(config)
	layout.with_starting_layout()
	var sim := SimulationController.new(config, layout)
	var group := _make_test_group(sim, "medium", 3)
	var result := sim.seating_manager.assign_seat(group)
	check_eq(result.get("action", ""), "bar", "the group is assigned to the bar")
	check_eq(group.members.size(), group.size, "the seated group has one member per person")
	var targets: Dictionary = {}
	for member in group.members:
		check(member.seat_slot >= 0, "each member owns a bar slot")
		check(not targets.has(member.seat_slot), "members never share one bar slot")
		targets[member.seat_slot] = true
		check(not member.path.is_empty(), "each member gets an individual path")
	sim.start()
	var ticks := 0
	while group.state == GuestGroup.State.WALKING_TO_SEAT and ticks < 400:
		sim.clock.step_once()
		ticks += 1
	check_eq(group.state, GuestGroup.State.STANDING_AT_BAR, "the group settles only after all members arrive")
	check(group.all_members_arrived(), "all bar members finished their own paths")
	for i in group.members.size():
		var member := group.members[i]
		check(member.position.distance_to(member.target_position) < 0.02,
			"member %d stands on its assigned slot" % i)
		for j in range(i + 1, group.members.size()):
			check(member.position.distance_to(group.members[j].position) >= 0.45,
				"settled bar members do not overlap")


func _test_disco_lights() -> void:
	check_eq(DiscoLight.COLOR_NAMES, ["red", "green", "blue"],
		"disco lights cycle through red, green and blue")
	check_eq(DiscoLight.SHAPE_NAMES, ["square", "circle", "triangle"],
		"disco lights cycle through square, circle and triangle")
	check(is_equal_approx(DiscoLight.NORMAL_SHAPE_INTERVAL, 1.0),
		"normal effect changes shape every second")
	check(is_equal_approx(DiscoLight.NORMAL_COLOR_INTERVAL, 1.5),
		"normal effect changes color every 1.5 seconds")
	check(is_equal_approx(DiscoLight.FAST_SHAPE_INTERVAL, 0.2),
		"fast effect changes shape every 0.2 seconds")
	check(is_equal_approx(DiscoLight.FAST_COLOR_INTERVAL, 0.4),
		"fast effect changes color every 0.4 seconds")
	check(is_equal_approx(DiscoLightRig.NORMAL_DURATION, 5.0),
		"normal effect lasts five seconds")
	check(is_equal_approx(DiscoLightRig.FAST_DURATION, 1.5),
		"fast effect lasts 1.5 seconds")

	var bounds := Rect2(0.0, 0.0, 800.0, 600.0)
	var light := DiscoLight.new()
	light.setup(12345, bounds)
	check(bounds.has_point(light.position), "a light spawns inside the venue frame")
	var start_shape := light.shape_index
	var start_color := light.color_index
	check_approx(light.current_speed(), DiscoLight.BASE_SPEED, 0.001,
		"a light starts at the normal movement speed")
	light.advance(0.99)
	check_eq(light.shape_changes, 0, "normal shape waits for one second")
	check_eq(light.color_changes, 0, "normal color waits for 1.5 seconds")
	light.advance(0.01)
	check_eq(light.shape_changes, 1, "normal shape changes after one second")
	check(light.shape_index != start_shape, "a shape change picks a different shape")
	light.advance(0.49)
	check_eq(light.color_changes, 0, "normal color has not changed before 1.5 seconds")
	check_eq(light.shape_changes, 1, "normal shape waits a full second for the next change")
	light.advance(0.01)
	check_eq(light.color_changes, 1, "normal color changes after 1.5 seconds")
	check(light.color_index != start_color, "a color change picks a different color")
	light.advance(3.5)
	check_eq(light.shape_changes, 5, "normal mode changes shape five times in five seconds")
	check_eq(light.color_changes, 3, "normal mode changes color three times in five seconds")

	light.set_fast_mode(true)
	check_approx(light.current_speed(), DiscoLight.BASE_SPEED * 3.0, 0.001,
		"fast mode moves three times faster")
	var fast_shape := light.shape_index
	var fast_color := light.color_index
	light.advance(0.19)
	check_eq(light.shape_changes, 5, "fast shape waits for 0.2 seconds")
	light.advance(0.01)
	check_eq(light.shape_changes, 6, "fast shape changes after 0.2 seconds")
	check(light.shape_index != fast_shape, "fast shape changes pick a different shape")
	light.advance(0.19)
	check_eq(light.color_changes, 3, "fast color waits for 0.4 seconds")
	light.advance(0.01)
	check_eq(light.shape_changes, 7, "fast shape changed twice by 0.4 seconds")
	check_eq(light.color_changes, 4, "fast color changes after 0.4 seconds")
	check(light.color_index != fast_color, "fast color changes pick a different color")
	light.free()

	var turning_light := DiscoLight.new()
	turning_light.setup(4242, bounds)
	turning_light.set_fast_mode(true)
	var direction_before := turning_light.movement_direction()
	check_eq(turning_light.direction_changes, 0, "fast mode starts on the current heading")
	turning_light.advance(0.2)
	check_eq(turning_light.shape_changes, 1, "fast mode changes shape before turning")
	check_eq(turning_light.direction_changes, 1, "every fast shape change also turns the light")
	var direction_after := turning_light.movement_direction()
	check(direction_before.dot(direction_after) < 0.5,
		"a fast shape change picks a clearly different direction")
	turning_light.free()

	var steady_light := DiscoLight.new()
	steady_light.setup(4243, bounds)
	var steady_direction := steady_light.movement_direction()
	steady_light.advance(1.0)
	check_eq(steady_light.shape_changes, 1, "normal shape still changes after one second")
	check_eq(steady_light.direction_changes, 0, "normal shape changes keep the movement direction")
	check(steady_direction.dot(steady_light.movement_direction()) > 0.99,
		"normal mode keeps moving in the same direction")
	steady_light.free()

	var rig := DiscoLightRig.new()
	rig.set_bounds(bounds)
	for count in range(0, 6):
		rig.set_light_count(count)
		check_eq(rig.light_count(), count, "rig spawns exactly %d reusable lights" % count)
	rig.set_light_count(9)
	check_eq(rig.light_count(), 5, "rig caps the light count at five")
	rig.set_light_count(-3)
	check_eq(rig.light_count(), 0, "rig clamps negative light counts to zero")
	rig.set_light_count(1)
	var rig_light: DiscoLight = rig.get_lights()[0]
	check(not rig.fast_mode, "the effect loop starts in normal mode")
	rig.advance(4.9)
	check(not rig.fast_mode, "normal mode is still active before five seconds")
	check_eq(rig_light.shape_changes, 4, "normal shape changed four times before five seconds")
	check_eq(rig_light.color_changes, 3, "normal color changed three times before five seconds")
	rig.advance(0.11)
	check(rig.fast_mode, "fast mode starts after five seconds")
	check_eq(rig_light.shape_changes, 5, "normal shape changed five times in five seconds")
	check_eq(rig_light.color_changes, 3, "normal color changed three times in five seconds")
	var shapes_before_fast := rig_light.shape_changes
	var colors_before_fast := rig_light.color_changes
	rig.advance(1.5)
	check(not rig.fast_mode, "fast mode lasts 1.5 seconds")
	check_eq(rig_light.shape_changes - shapes_before_fast, 7,
		"fast shape changes seven times in 1.5 seconds")
	check_eq(rig_light.color_changes - colors_before_fast, 3,
		"fast color changes three times in 1.5 seconds")
	rig.advance(5.0)
	check(rig.fast_mode, "normal and fast effects loop alternately")

	rig.set_light_count(0)
	var idle_rig := DiscoLightRig.new()
	idle_rig.set_bounds(bounds)
	idle_rig.advance(100.0)
	check(not idle_rig.fast_mode, "the effect loop waits while there are no lights")
	idle_rig.set_light_count(1)
	idle_rig.advance(4.9)
	check(not idle_rig.fast_mode, "a newly spawned light starts in normal mode")
	idle_rig.free()

	rig.set_light_count(5)
	var min_pos := Vector2(INF, INF)
	var max_pos := Vector2(-INF, -INF)
	var all_inside := true
	for _step in 600:
		rig.advance(0.1)
		for moving_light in rig.get_lights():
			var p := moving_light.position
			if p.x < bounds.position.x - 0.001 or p.x > bounds.end.x + 0.001 \
					or p.y < bounds.position.y - 0.001 or p.y > bounds.end.y + 0.001:
				all_inside = false
			min_pos.x = minf(min_pos.x, p.x)
			min_pos.y = minf(min_pos.y, p.y)
			max_pos.x = maxf(max_pos.x, p.x)
			max_pos.y = maxf(max_pos.y, p.y)
	check(all_inside, "disco lights stay inside the venue frame")
	check((max_pos.x - min_pos.x) / bounds.size.x > 0.75,
		"disco lights roam across most of the venue width")
	check((max_pos.y - min_pos.y) / bounds.size.y > 0.75,
		"disco lights roam across most of the venue height")
	rig.free()


func _test_member_paths_to_shared_table() -> void:
	var config := ConfigManager.new()
	config.set_value("base_arrival_attempt_rate", 0.0)
	config.set_value("shared_table_chance_pct", 100.0)
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	var table: VenueObject = layout.add_object(VenueObject.Type.TABLE, Vector2i(13, 6))["object"]
	var sim := SimulationController.new(config, layout)
	var first := _make_test_group(sim, "medium", 2)
	var origin := Vector2i(floori(first.position.x), floori(first.position.y))
	var first_option := sim.seating_manager._make_option(first, table, "table", origin)
	check(not first_option.is_empty(), "a table option is reachable")
	sim.seating_manager._apply_assignment(first, first_option)
	check_eq(first.table_slot_indices.size(), first.size, "each table guest gets a slot index")
	var first_indices := first.table_slot_indices.duplicate()
	var second := _make_test_group(sim, "medium", 2)
	var second_option := sim.seating_manager._make_option(second, table, "table", origin)
	check(not second_option.is_empty(), "a shared table still has room")
	sim.seating_manager._apply_assignment(second, second_option)
	check_eq(first.table_slot_indices, first_indices, "an existing group keeps its table slots")
	for slot in second.table_slot_indices:
		check(not first_indices.has(slot), "shared table slots are never reused")
	sim.start()
	var ticks := 0
	while (first.state == GuestGroup.State.WALKING_TO_SEAT
			or second.state == GuestGroup.State.WALKING_TO_SEAT) and ticks < 400:
		sim.clock.step_once()
		ticks += 1
	check_eq(first.state, GuestGroup.State.SEATED, "the first table group settles")
	check_eq(second.state, GuestGroup.State.SEATED, "the second table group settles")
	var all_points: Array[Vector2] = []
	for group in [first, second]:
		for member in (group as GuestGroup).members:
			all_points.append(member.position)
	for i in all_points.size():
		for j in range(i + 1, all_points.size()):
			check(all_points[i].distance_to(all_points[j]) >= 0.4,
				"shared table guests do not overlap")


