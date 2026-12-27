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


func _disco_inside(bounds: Rect2, point: Vector2) -> bool:
	return point.x >= bounds.position.x - 0.001 \
		and point.x <= bounds.end.x + 0.001 \
		and point.y >= bounds.position.y - 0.001 \
		and point.y <= bounds.end.y + 0.001


func _test_disco_lights() -> void:
	_test_disco_light_tuning_and_palette()
	_test_disco_light_flow_actor()
	_test_disco_light_mode_cycle()
	_test_disco_light_groove()
	_test_disco_light_peak()
	_test_disco_light_coverage_counts_and_delta()


func _test_disco_light_tuning_and_palette() -> void:
	check_eq(DiscoLight.COLOR_NAMES, ["red", "green", "blue"],
		"disco lights cycle through red, green and blue")
	check_eq(DiscoLight.SHAPE_NAMES, ["square", "circle", "triangle"],
		"disco lights cycle through square, circle and triangle")
	check_eq(DiscoLightTuning.MODE_SEQUENCE, [
		DiscoLightTuning.Mode.FLOW,
		DiscoLightTuning.Mode.GROOVE,
		DiscoLightTuning.Mode.FLOW,
		DiscoLightTuning.Mode.PEAK,
		DiscoLightTuning.Mode.FLOW,
	], "the automatic mode cycle follows the five-step sequence")
	check_eq(DiscoLightTuning.MODE_DURATION_MIN, [18.0, 10.0, 8.0, 5.0, 15.0],
		"mode minimum durations match the designed cycle")
	check_eq(DiscoLightTuning.MODE_DURATION_MAX, [24.0, 14.0, 12.0, 7.0, 22.0],
		"mode maximum durations match the designed cycle")
	check(DiscoLightTuning.MODE_TRANSITION_MIN >= 1.0
		and DiscoLightTuning.MODE_TRANSITION_MAX <= 1.5,
		"mode transitions last 1 to 1.5 seconds")
	check(DiscoLightTuning.FLOW_COLOR_INTERVAL_MIN >= 2.0
		and DiscoLightTuning.FLOW_COLOR_INTERVAL_MAX <= 3.0,
		"flow colors change roughly every 2 to 3 seconds")
	check(DiscoLightTuning.FLOW_ORBIT_CYCLE_MIN >= 5.0
		and DiscoLightTuning.FLOW_ORBIT_CYCLE_MAX <= 7.0,
		"flow movement cycles last about 5 to 7 seconds")
	check(DiscoLightTuning.GROOVE_CYCLE_MIN >= 2.0
		and DiscoLightTuning.GROOVE_CYCLE_MAX <= 3.0,
		"groove movement cycles last about 2 to 3 seconds")
	check(DiscoLightTuning.GROOVE_PATTERN_MIN >= 5.0
		and DiscoLightTuning.GROOVE_PATTERN_MAX <= 7.0,
		"groove changes movement pattern every 5 to 7 seconds")
	check(DiscoLightTuning.GROOVE_COLOR_STEP_MIN >= 0.3
		and DiscoLightTuning.GROOVE_COLOR_STEP_MAX <= 0.5,
		"groove color chase steps happen every 0.3 to 0.5 seconds")
	check(DiscoLightTuning.GROOVE_COLOR_FADE_MIN >= 0.6
		and DiscoLightTuning.GROOVE_COLOR_FADE_MAX <= 1.0,
		"groove color changes blend over 0.6 to 1 second")
	check(DiscoLightTuning.PEAK_CYCLE_MIN >= 1.5
		and DiscoLightTuning.PEAK_CYCLE_MAX <= 2.5,
		"peak movement cycles last about 1.5 to 2.5 seconds")
	check(DiscoLightTuning.PEAK_COLOR_STEP_MIN >= 0.2
		and DiscoLightTuning.PEAK_COLOR_STEP_MAX <= 0.35,
		"peak color chase steps happen every 0.2 to 0.35 seconds")
	check(DiscoLightTuning.PEAK_COLOR_FADE_MAX <= 0.35,
		"peak color changes are sharper")
	check(DiscoLightTuning.FLOW_INTENSITY < DiscoLightTuning.GROOVE_INTENSITY
		and DiscoLightTuning.GROOVE_INTENSITY < DiscoLightTuning.PEAK_INTENSITY,
		"brightness increases from flow to groove to peak")
	check(DiscoLightTuning.PEAK_WHITE_ACCENT_CHANCE > 0.0
		and DiscoLightTuning.PEAK_WHITE_ACCENT_CHANCE < 1.0,
		"peak uses white accents occasionally")

	var rgb := DiscoLightTuning.TRUE_RGB_COLORS
	check(rgb[0].r > rgb[0].g * 3.0 and rgb[0].r > rgb[0].b * 3.0,
		"red is a true red lens color")
	check(rgb[1].g > rgb[1].r * 3.0 and rgb[1].g > rgb[1].b * 2.0,
		"green is a true green lens color")
	check(rgb[2].b > rgb[2].r * 3.0 and rgb[2].b > rgb[2].g * 3.0,
		"blue is a true blue lens color")
	var peak_rgb := DiscoLightTuning.PEAK_RGB_COLORS
	check(peak_rgb[0].r >= rgb[0].r and peak_rgb[1].g > rgb[1].g
		and peak_rgb[2].b >= rgb[2].b,
		"peak uses a more saturated RGB palette")

	var bounds := Rect2(0.0, 0.0, 800.0, 600.0)
	var light := DiscoLight.new()
	light.setup(12345, bounds)
	check(_disco_inside(bounds, light.position), "a light spawns inside the venue frame")
	check_eq(light.current_mode(), DiscoLightTuning.Mode.FLOW,
		"a spawned light starts in flow mode")
	check(light.current_color_name() in DiscoLight.COLOR_NAMES,
		"a light starts with a valid RGB color")
	check(light.current_shape_name() in DiscoLight.SHAPE_NAMES,
		"a light starts with a valid shape")
	light.free()


func _test_disco_light_flow_actor() -> void:
	var bounds := Rect2(0.0, 0.0, 800.0, 600.0)
	var light := DiscoLight.new()
	light.setup(12345, bounds)
	var dt := 1.0 / 60.0
	var time := 0.0
	var kinds: Dictionary = {}
	var stationary_hold_frames := 0
	var stationary_color_frames := 0
	var max_color_step := 0.0
	var max_position_step := 0.0
	var all_inside := true
	var previous_color := light.effective_color()
	var previous_position := light.position
	while time < 35.0:
		light.advance(dt)
		time += dt
		kinds[light.active_motion_kind()] = true
		all_inside = all_inside and _disco_inside(bounds, light.position)
		var color := light.effective_color()
		var color_step := maxf(absf(color.r - previous_color.r),
			maxf(absf(color.g - previous_color.g), absf(color.b - previous_color.b)))
		max_color_step = maxf(max_color_step, color_step)
		max_position_step = maxf(max_position_step,
			light.position.distance_to(previous_position))
		if light.is_holding() and light.is_stationary():
			stationary_hold_frames += 1
			if not color.is_equal_approx(previous_color):
				stationary_color_frames += 1
		previous_color = color
		previous_position = light.position
	check(all_inside, "flow lights stay inside the venue frame")
	check(kinds.has(DiscoLightTuning.MotionKind.ORBIT),
		"flow uses circular/elliptical orbits")
	check(kinds.has(DiscoLightTuning.MotionKind.SWEEP_HORIZONTAL)
		or kinds.has(DiscoLightTuning.MotionKind.SWEEP_DIAGONAL),
		"flow periodically performs slow sweeps")
	check(kinds.has(DiscoLightTuning.MotionKind.HOLD),
		"flow sometimes stops on a position")
	check(stationary_hold_frames > 10,
		"a flow light remains still during its pauses")
	check(stationary_color_frames > 5,
		"a paused flow light changes color while stationary")
	check(max_color_step < 0.06,
		"flow colors blend smoothly instead of changing abruptly")
	check(max_position_step < 8.0,
		"flow movement never teleports between frames")
	check(light.color_changes >= 8,
		"flow changes color repeatedly over 35 seconds")
	check(light.shape_changes >= 4,
		"flow changes shape on its own independent timer")
	check(light.hold_color_accents > 0,
		"holds coordinate a color change accent")
	light.free()

	# Multiple flow lights keep slight phase differences instead of lockstep.
	var rig := DiscoLightRig.new()
	rig.set_bounds(bounds)
	rig.set_light_count(5)
	var first_color_time: Array[float] = []
	first_color_time.resize(5)
	first_color_time.fill(-1.0)
	time = 0.0
	while time < 4.0:
		rig.advance(dt)
		time += dt
		for i in rig.get_lights().size():
			if first_color_time[i] < 0.0 and rig.get_lights()[i].color_changes > 0:
				first_color_time[i] = time
	check(rig.current_mode() == DiscoLightTuning.Mode.FLOW,
		"standalone rigs begin in flow mode")
	var earliest := INF
	var latest := -INF
	for stamp in first_color_time:
		earliest = minf(earliest, stamp)
		latest = maxf(latest, stamp)
	check(latest - earliest > 0.08,
		"flow lights have staggered color phases")
	rig.free()


func _test_disco_light_mode_cycle() -> void:
	var bounds := Rect2(0.0, 0.0, 800.0, 600.0)
	var rig := DiscoLightRig.new()
	rig.set_bounds(bounds)
	rig.set_light_count(1)
	var light: DiscoLight = rig.get_lights()[0]
	var first_flow_duration := rig.mode_duration()
	check(first_flow_duration >= DiscoLightTuning.MODE_DURATION_MIN[0]
		and first_flow_duration <= DiscoLightTuning.MODE_DURATION_MAX[0],
		"the first flow step rolls a duration in 18 to 24 seconds")
	var dt := 1.0 / 60.0
	var time := 0.0
	var step_start := 0.0
	var current_step := rig.cycle_step()
	var completed_step_durations: Array[float] = []
	var rolled_durations: Array[float] = [first_flow_duration]
	var transition_lengths: Array[float] = []
	var max_transition_jump := 0.0
	var all_inside := true
	var transition_was_active := false
	var transition_started_at := -1.0
	var previous_position := light.position
	var speed_sums: Dictionary = {}
	var speed_counts: Dictionary = {}
	var mode_checks: Dictionary = {}
	while time < 130.0 and completed_step_durations.size() < 6:
		transition_was_active = rig.is_transitioning()
		if transition_was_active and transition_started_at < 0.0:
			transition_started_at = time
		rig.advance(dt)
		time += dt
		all_inside = all_inside and _disco_inside(bounds, light.position)
		var position_step := light.position.distance_to(previous_position)
		if rig.is_transitioning():
			max_transition_jump = maxf(max_transition_jump, position_step)
		previous_position = light.position
		if transition_was_active and not rig.is_transitioning():
			transition_lengths.append(time - transition_started_at)
			transition_started_at = -1.0
		if not rig.is_transitioning() and rig.mode_elapsed() > 2.0:
			var mode_name := rig.current_mode_name()
			speed_sums[mode_name] = speed_sums.get(mode_name, 0.0) + light.current_speed()
			speed_counts[mode_name] = speed_counts.get(mode_name, 0) + 1
			mode_checks[mode_name] = true
		if rig.cycle_step() != current_step:
			var duration := time - step_start
			completed_step_durations.append(duration)
			var previous_step := current_step
			current_step = rig.cycle_step()
			rolled_durations.append(rig.mode_duration())
			step_start = time
			check(duration >= DiscoLightTuning.MODE_DURATION_MIN[previous_step] - 0.08
				and duration <= DiscoLightTuning.MODE_DURATION_MAX[previous_step] + 0.08,
				"mode step %d lasts within its designed range" % previous_step)
	check(all_inside, "a light stays inside bounds for a full mode cycle")
	check_eq(completed_step_durations.size(), 6,
		"the automatic cycle completes all five steps and starts the next cycle")
	check(max_transition_jump < 10.0,
		"mode transitions preserve motion without teleporting")
	check(rig.transition_count() >= 4,
		"all mode changes trigger a smooth transition")
	check(transition_lengths.size() >= 4,
		"transition durations were observed")
	for length in transition_lengths:
		check(length >= DiscoLightTuning.MODE_TRANSITION_MIN - 0.08
			and length <= DiscoLightTuning.MODE_TRANSITION_MAX + 0.08,
			"each mode transition lasts 1 to 1.5 seconds")
	check(mode_checks.has("flow") and mode_checks.has("groove") and mode_checks.has("peak"),
		"the cycle visits flow, groove and peak modes")
	var flow_avg := float(speed_sums.get("flow", 0.0)) / maxf(1.0, float(speed_counts.get("flow", 0)))
	var groove_avg := float(speed_sums.get("groove", 0.0)) / maxf(1.0, float(speed_counts.get("groove", 0)))
	var peak_avg := float(speed_sums.get("peak", 0.0)) / maxf(1.0, float(speed_counts.get("peak", 0)))
	check(groove_avg > flow_avg * 1.2,
		"groove moves noticeably faster than flow")
	check(peak_avg > groove_avg * 1.15,
		"peak moves noticeably faster than groove")
	check(rolled_durations[5] >= DiscoLightTuning.MODE_DURATION_MIN[0]
		and rolled_durations[5] <= DiscoLightTuning.MODE_DURATION_MAX[0],
		"the second cycle rolls a fresh flow duration in range")
	check(not is_equal_approx(rolled_durations[5], rolled_durations[0]),
		"mode durations vary between cycles")
	rig.free()


func _test_disco_light_groove() -> void:
	var bounds := Rect2(0.0, 0.0, 1000.0, 640.0)
	var rig := DiscoLightRig.new()
	rig.set_bounds(bounds)
	rig.set_light_count(4)
	var dt := 1.0 / 60.0
	var time := 0.0
	while rig.current_mode() != DiscoLightTuning.Mode.GROOVE and time < 40.0:
		rig.advance(0.05)
		time += 0.05
	check(rig.current_mode() == DiscoLightTuning.Mode.GROOVE,
		"the rig reaches groove mode")
	check_eq(rig.current_mode_name(), "groove", "groove has its own mode name")
	var previous_colors: Array[int] = []
	for light in rig.get_lights():
		previous_colors.append(light.color_index)
	var last_group := -1
	var group_events := 0
	var alternating_events := 0
	var one_group_at_a_time := true
	var whole_group_updated := true
	var group_colors_synced := true
	var event_times: Array[float] = []
	var coordinated_holds := false
	var first_pattern_change_time := -1.0
	var last_motion_kind := rig.current_motion_kind()
	time = 0.0
	while rig.current_mode() == DiscoLightTuning.Mode.GROOVE and time < 16.0:
		rig.advance(dt)
		time += dt
		if rig.current_motion_kind() != last_motion_kind:
			if first_pattern_change_time < 0.0:
				first_pattern_change_time = time
			last_motion_kind = rig.current_motion_kind()
		if not coordinated_holds:
			var any_still_holding := false
			var any_moving := false
			for light in rig.get_lights():
				if light.is_holding() and light.is_stationary():
					any_still_holding = true
				elif light.current_speed() > 40.0:
					any_moving = true
			coordinated_holds = any_still_holding and any_moving
		var changed: Array[int] = []
		for i in rig.get_lights().size():
			var light: DiscoLight = rig.get_lights()[i]
			if light.color_index != previous_colors[i]:
				changed.append(i)
				previous_colors[i] = light.color_index
		if changed.is_empty():
			continue
		event_times.append(time)
		var first_group := changed[0] % 2
		var target_color: int = rig.get_lights()[changed[0]].color_index
		for idx in changed:
			if idx % 2 != first_group:
				one_group_at_a_time = false
			if rig.get_lights()[idx].color_index != target_color:
				group_colors_synced = false
		for i in rig.get_lights().size():
			if i % 2 == first_group:
				if rig.get_lights()[i].color_index != target_color:
					whole_group_updated = false
					group_colors_synced = false
		if first_group != last_group:
			alternating_events += 1
		last_group = first_group
		group_events += 1
	check(one_group_at_a_time, "groove updates one group at a time")
	check(whole_group_updated, "all lights in the active groove group change together")
	check(group_colors_synced, "each groove group shares one coordinated color")
	check(alternating_events == group_events and group_events >= 8,
		"groove groups alternate in a color chase")
	check(coordinated_holds, "groove alternates held and moving groups")
	check(first_pattern_change_time >= DiscoLightTuning.GROOVE_PATTERN_MIN - 0.1
		and first_pattern_change_time <= DiscoLightTuning.GROOVE_PATTERN_MAX + 0.1,
		"groove switches movement pattern every 5 to 7 seconds")
	var interval_sum := 0.0
	var interval_count := 0
	for i in range(1, event_times.size()):
		var interval := event_times[i] - event_times[i - 1]
		check(interval >= 0.25 and interval <= 0.56,
			"groove chase step stays near the 0.3 to 0.5 second cadence")
		interval_sum += interval
		interval_count += 1
	if interval_count > 0:
		check(interval_sum / float(interval_count) >= 0.3
			and interval_sum / float(interval_count) <= 0.5,
			"groove chase averages a coordinated 0.3 to 0.5 second step")
	rig.free()

	# Single-light groove works without group alternation.
	rig = DiscoLightRig.new()
	rig.set_bounds(bounds)
	rig.set_light_count(1)
	time = 0.0
	while rig.current_mode() != DiscoLightTuning.Mode.GROOVE and time < 40.0:
		rig.advance(0.05)
		time += 0.05
	check_eq(rig.light_count(), 1, "groove works with a single light")
	var single_light: DiscoLight = rig.get_lights()[0]
	var previous_color := single_light.color_index
	var single_events := 0
	time = 0.0
	while rig.current_mode() == DiscoLightTuning.Mode.GROOVE and time < 2.5:
		rig.advance(dt)
		time += dt
		if single_light.color_index != previous_color:
			previous_color = single_light.color_index
			single_events += 1
	check(single_events >= 4,
		"a single groove light still runs the color chase on its own")
	rig.free()


func _test_disco_light_peak() -> void:
	var bounds := Rect2(0.0, 0.0, 1000.0, 640.0)
	var rig := DiscoLightRig.new()
	rig.set_bounds(bounds)
	rig.set_light_count(3)
	var time := 0.0
	while rig.current_mode() != DiscoLightTuning.Mode.PEAK and time < 75.0:
		rig.advance(0.05)
		time += 0.05
	check(rig.current_mode() == DiscoLightTuning.Mode.PEAK,
		"the automatic cycle reaches peak mode")
	check_eq(rig.current_mode_name(), "peak", "peak has its own mode name")
	var dt := 1.0 / 60.0
	var previous_colors: Array[int] = []
	for light in rig.get_lights():
		previous_colors.append(light.color_index)
	var event_indices: Array[int] = []
	var event_times: Array[float] = []
	var no_simultaneous_changes := true
	var pulse_frames := 0
	var light_frames := 0
	var white_active_seen := false
	var max_intensity := 0.0
	var stationary_hold_seen := false
	var motion_kinds: Dictionary = {}
	time = 0.0
	while rig.current_mode() == DiscoLightTuning.Mode.PEAK and time < 12.0:
		rig.advance(dt)
		time += dt
		motion_kinds[rig.current_motion_kind()] = true
		var changed: Array[int] = []
		for i in rig.get_lights().size():
			var light: DiscoLight = rig.get_lights()[i]
			light_frames += 1
			if light.is_pulse_active():
				pulse_frames += 1
				max_intensity = maxf(max_intensity, light.current_intensity())
			if light.is_white_accent_active():
				white_active_seen = true
			if light.is_holding() and light.is_stationary():
				stationary_hold_seen = true
			if light.color_index != previous_colors[i]:
				changed.append(i)
				previous_colors[i] = light.color_index
		if changed.size() > 1:
			no_simultaneous_changes = false
		if changed.size() == 1:
			event_indices.append(changed[0])
			event_times.append(time)
	check(no_simultaneous_changes, "peak chases colors across one light at a time")
	check(event_indices.size() >= 10,
		"peak performs frequent single-light color steps")
	var sequential := true
	for i in range(1, event_indices.size()):
		if (event_indices[i] - event_indices[i - 1] + 3) % 3 != 1:
			sequential = false
	check(sequential, "peak color chase moves sequentially between lights")
	var changed_per_light: Array[int] = [0, 0, 0]
	for idx in event_indices:
		changed_per_light[idx] += 1
	check(changed_per_light[0] > 0 and changed_per_light[1] > 0 and changed_per_light[2] > 0,
		"every light participates in the peak color chase")
	var interval_sum := 0.0
	for i in range(1, event_times.size()):
		var interval := event_times[i] - event_times[i - 1]
		interval_sum += interval
		check(interval >= 0.15 and interval <= 0.4,
			"peak chase steps stay near 0.2 to 0.35 seconds")
	if event_times.size() > 1:
		var average_interval := interval_sum / float(event_times.size() - 1)
		check(average_interval >= 0.2 and average_interval <= 0.35,
			"peak color chase averages 0.2 to 0.35 seconds")
	check(stationary_hold_seen, "peak alternates bursts with short stationary holds")
	check(motion_kinds.has(DiscoLightTuning.MotionKind.ORBIT)
		and motion_kinds.has(DiscoLightTuning.MotionKind.SWEEP_DIAGONAL),
		"peak alternates circular and diagonal trajectories")
	var total_pulses := 0
	var total_white_accents := 0
	for light in rig.get_lights():
		total_pulses += light.pulse_count
		total_white_accents += light.white_accent_count
	check(total_pulses > 0 and max_intensity > DiscoLightTuning.PEAK_INTENSITY * 1.1,
		"peak pulses brightness accents above the base intensity")
	check(light_frames > 0 and float(pulse_frames) / float(light_frames) < 0.5,
		"peak pulses are short accents, not a continuous strobe")
	check(total_white_accents > 0 and white_active_seen,
		"peak occasionally adds a white light accent")
	rig.free()


func _test_disco_light_coverage_counts_and_delta() -> void:
	var bounds := Rect2(0.0, 0.0, 800.0, 600.0)
	var dt := 0.05
	for count in [1, 2, 3, 5, 7, 12]:
		var rig := DiscoLightRig.new()
		rig.set_bounds(bounds)
		rig.set_light_count(count)
		check_eq(rig.light_count(), count,
			"the rig supports %d lights" % count)
		check_eq(rig.get_child_count(), count,
			"the rig reuses exactly %d light nodes" % count)
		var time := 0.0
		var inside := true
		var child_count := rig.get_child_count()
		while time < 30.0:
			rig.advance(dt)
			time += dt
			for light in rig.get_lights():
				inside = inside and _disco_inside(bounds, light.position)
		check(inside, "%d-light rig stays inside bounds through a mode change" % count)
		check(rig.current_mode() == DiscoLightTuning.Mode.GROOVE,
			"%d lights follow the automatic mode schedule" % count)
		check_eq(rig.light_count(), count,
			"the %d-light pool stays stable during effects" % count)
		check_eq(rig.get_child_count(), child_count,
			"no extra nodes are created while %d lights animate" % count)
		rig.free()

	# Zero lights idle the director and later restart cleanly.
	var idle_rig := DiscoLightRig.new()
	idle_rig.set_bounds(bounds)
	idle_rig.advance(100.0)
	check_eq(idle_rig.light_count(), 0, "an empty rig creates no lights")
	check_eq(idle_rig.mode_elapsed(), 0.0,
		"the mode clock waits while there are no lights")
	idle_rig.set_light_count(2)
	check_eq(idle_rig.light_count(), 2, "lights can be added after idling")
	idle_rig.advance(1.0)
	check(idle_rig.is_inside_tree() == false, "standalone rigs are usable headless")
	check(idle_rig.mode_elapsed() > 0.9,
		"the director starts once lights exist")
	idle_rig.free()

	# Five lights roam across the whole venue frame over a full cycle.
	var rig := DiscoLightRig.new()
	rig.set_bounds(bounds)
	rig.set_light_count(5)
	var time := 0.0
	var min_pos := Vector2(INF, INF)
	var max_pos := Vector2(-INF, -INF)
	var all_inside := true
	var child_count := rig.get_child_count()
	while time < 75.0:
		rig.advance(dt)
		time += dt
		for light in rig.get_lights():
			all_inside = all_inside and _disco_inside(bounds, light.position)
			min_pos.x = minf(min_pos.x, light.position.x)
			min_pos.y = minf(min_pos.y, light.position.y)
			max_pos.x = maxf(max_pos.x, light.position.x)
			max_pos.y = maxf(max_pos.y, light.position.y)
	check(all_inside, "five roaming lights stay inside the venue frame")
	check((max_pos.x - min_pos.x) / bounds.size.x > 0.8,
		"disco lights roam across most of the venue width")
	check((max_pos.y - min_pos.y) / bounds.size.y > 0.8,
		"disco lights roam across most of the venue height")
	check(rig.light_count() == 5 and rig.get_child_count() == child_count,
		"five lights run a full cycle without creating or destroying nodes")
	rig.free()

	# Delta-time independence: 30 FPS and 120 FPS runs match closely.
	var slow := DiscoLightRig.new()
	var fast := DiscoLightRig.new()
	slow.set_bounds(bounds)
	fast.set_bounds(bounds)
	slow.set_light_count(3)
	fast.set_light_count(3)
	var elapsed := 0.0
	while elapsed < 8.0 - 0.0001:
		var step := minf(1.0 / 30.0, 8.0 - elapsed)
		slow.advance(step)
		elapsed += step
	elapsed = 0.0
	while elapsed < 8.0 - 0.0001:
		var step := minf(1.0 / 120.0, 8.0 - elapsed)
		fast.advance(step)
		elapsed += step
	check_eq(slow.current_mode(), fast.current_mode(),
		"30 FPS and 120 FPS runs stay in the same mode")
	check(absf(slow.mode_elapsed() - fast.mode_elapsed()) < 0.1,
		"30 FPS and 120 FPS mode clocks stay in sync")
	for i in 3:
		var slow_light: DiscoLight = slow.get_lights()[i]
		var fast_light: DiscoLight = fast.get_lights()[i]
		check(slow_light.position.distance_to(fast_light.position) < 25.0,
			"light %d reaches nearly the same position at 30 and 120 FPS" % i)
		check(absf(slow_light.color_changes - fast_light.color_changes) <= 1,
			"light %d changes color similarly at 30 and 120 FPS" % i)
	slow.free()
	fast.free()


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


