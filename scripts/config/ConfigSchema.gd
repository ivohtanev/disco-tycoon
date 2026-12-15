class_name ConfigSchema
extends RefCounted

## Central definition of every tunable Developer Mode parameter.
## The SettingsPanel builds its controls from these descriptors, and
## ConfigManager validates values against them. No simulation script
## should hardcode balance values.

const CATEGORIES: Array[Dictionary] = [
	{"id": "simulation", "name": "Simulation & Randomness"},
	{"id": "popularity", "name": "Popularity & Arrivals"},
	{"id": "segments", "name": "Guest Segments & Budgets"},
	{"id": "groups", "name": "Group Size & Preferences"},
	{"id": "stay", "name": "Stay Duration & Patience"},
	{"id": "seating", "name": "Seating & Shared Tables"},
	{"id": "priority", "name": "Service Priority"},
	{"id": "bar", "name": "Bar & Orders"},
	{"id": "waitresses", "name": "Waitresses & Service Upgrades"},
	{"id": "dj", "name": "DJ & Soundtrack"},
	{"id": "economy", "name": "Economy"},
	{"id": "navigation", "name": "Navigation & Layout"},
	{"id": "debug", "name": "Debug & Telemetry"},
]

const SEGMENT_KEYS: Array[String] = [
	"id", "name", "color", "budget_mean", "weight_low_pop", "weight_high_pop",
	"stay_min_min", "stay_max_min", "stay_multiplier", "patience_min_sec", "patience_max_sec",
	"bar_pref", "table_pref", "vip_pref", "special",
]

static var _parameters: Array[Dictionary] = []


static func get_categories() -> Array[Dictionary]:
	return CATEGORIES


static func get_parameters() -> Array[Dictionary]:
	if _parameters.is_empty():
		_parameters = _build_parameters()
	return _parameters


static func get_param(id: String) -> Dictionary:
	for param in get_parameters():
		if param["id"] == id:
			return param
	return {}


static func get_category_params(category_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for param in get_parameters():
		if param["category"] == category_id:
			result.append(param)
	return result


static func _p(id: String, category: String, name: String, description: String, type: String,
		default_value: Variant, min_value: Variant, max_value: Variant, step: float,
		unit: String, scope: String) -> Dictionary:
	return {
		"id": id,
		"category": category,
		"name": name,
		"description": description,
		"type": type,
		"default": default_value,
		"min": min_value,
		"max": max_value,
		"step": step,
		"unit": unit,
		"scope": scope,
	}


static func _build_parameters() -> Array[Dictionary]:
	var params: Array[Dictionary] = []

	# --- Simulation & Randomness -------------------------------------------------
	params.append(_p("sim_tick", "simulation", "Simulation tick", "Fixed simulation step duration in seconds.",
		"float", 0.25, 0.05, 1.0, 0.05, "s", "instant"))
	params.append(_p("sim_speed", "simulation", "Simulation speed", "Simulation speed multiplier. Separate from the random seed.",
		"float", 1.0, 0.25, 8.0, 0.25, "x", "instant"))
	params.append(_p("random_seed", "simulation", "Random seed", "Central seed for all simulation RNG streams. Applied on Reset.",
		"int", 12345, 0, 2147483647, 1, "", "reset"))
	params.append(_p("max_active_persons", "simulation", "Maximum active guest persons", "Hard cap on guests inside the venue at the same time.",
		"int", 30, 5, 200, 1, "persons", "instant"))

	# --- Popularity & Arrivals ---------------------------------------------------
	params.append(_p("popularity", "popularity", "Popularity", "Starting popularity. Live changes through this row also affect the running simulation.",
		"float", 10.0, 0.0, 100.0, 1.0, "", "instant"))
	params.append(_p("base_arrival_attempt_rate", "popularity", "Base arrival attempt rate", "Potential guest groups generated per simulation minute before the visit decision.",
		"float", 8.0, 0.0, 10.0, 0.1, "groups/min", "instant"))
	params.append(_p("popularity_impact_visit", "popularity", "Popularity impact on visit probability", "Strength of the popularity curve applied to the visit chance.",
		"float", 1.0, 0.1, 3.0, 0.05, "x", "instant"))
	params.append(_p("base_visit_probability_pct", "popularity", "Base visit probability", "Visit probability at 50 popularity before randomness.",
		"float", 85.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("arrival_randomness_pct", "popularity", "Arrival randomness", "Random swing applied to the visit probability.",
		"float", 30.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("popularity_impact_wealth_mix_pct", "popularity", "Popularity impact on client wealth mix", "How strongly popularity shifts segment weights between low and high popularity.",
		"float", 60.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("max_active_groups", "popularity", "Maximum active groups", "Hard cap on guest groups inside the venue.",
		"int", 30, 1, 100, 1, "groups", "instant"))
	params.append(_p("special_guest_chance_pct", "popularity", "Special guest chance", "Chance that an accepted arrival is forced to the special/VIP segment.",
		"float", 1.0, 0.0, 20.0, 0.1, "%", "instant"))
	params.append(_p("special_guest_refusal_chance_pct", "popularity", "Special guest refusal chance at low venue quality", "Maximum refusal probability at zero venue quality. Scales down as quality rises.",
		"float", 90.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("pop_gain_positive", "popularity", "Popularity gain for positive guest experience", "Small popularity gain on a happy departure.",
		"float", 0.05, 0.0, 1.0, 0.01, "", "instant"))
	params.append(_p("pop_loss_unhappy", "popularity", "Popularity loss for unhappy departure", "Popularity loss when a guest leaves unhappy.",
		"float", -0.1, -1.0, 0.0, 0.01, "", "instant"))
	params.append(_p("pop_gain_special", "popularity", "Popularity gain for special guest visit", "Popularity gain when a special guest enters the venue.",
		"float", 0.1, 0.0, 2.0, 0.01, "", "instant"))
	params.append(_p("repeated_poor_service_multiplier", "popularity", "Repeated poor service loss multiplier", "Extra loss multiplier applied when unhappy departures repeat.",
		"float", 1.0, 0.0, 5.0, 0.1, "x", "instant"))
	params.append(_p("feedback_marker_duration_sec", "popularity", "Feedback marker duration", "Lifetime of the + / - debug markers above groups.",
		"float", 2.0, 0.5, 10.0, 0.5, "s", "instant"))

	# --- Guest Segments & Budgets ------------------------------------------------
	params.append(_p("budget_variation_pct", "segments", "Budget variation", "Random variation around the segment mean budget.",
		"float", 25.0, 0.0, 100.0, 1.0, "%", "new_group"))

	# --- Group Size & Preferences ------------------------------------------------
	params.append(_p("group_size_1_pct", "groups", "Group size 1 probability", "Relative weight for single guests. Weights are normalized.",
		"float", 25.0, 0.0, 100.0, 1.0, "%", "new_group"))
	params.append(_p("group_size_2_pct", "groups", "Group size 2 probability", "Relative weight for pairs. Weights are normalized.",
		"float", 35.0, 0.0, 100.0, 1.0, "%", "new_group"))
	params.append(_p("group_size_3_4_pct", "groups", "Group size 3-4 probability", "Relative weight for groups of three or four. Weights are normalized.",
		"float", 30.0, 0.0, 100.0, 1.0, "%", "new_group"))
	params.append(_p("group_size_5_plus_pct", "groups", "Group size 5+ probability", "Relative weight for large groups. Weights are normalized.",
		"float", 10.0, 0.0, 100.0, 1.0, "%", "new_group"))
	params.append(_p("group_size_5_plus_max", "groups", "Maximum size for 5+ groups", "Upper bound when rolling a 5+ group.",
		"int", 8, 5, 12, 1, "persons", "new_group"))
	params.append(_p("bar_preference_weight", "groups", "Bar preference weight", "Global multiplier for segment preference for standing at the bar.",
		"float", 50.0, 0.0, 100.0, 1.0, "", "instant"))
	params.append(_p("table_preference_weight", "groups", "Ordinary table preference weight", "Global multiplier for segment preference for ordinary tables.",
		"float", 50.0, 0.0, 100.0, 1.0, "", "instant"))
	params.append(_p("vip_preference_weight", "groups", "VIP preference weight", "Global multiplier for segment preference for VIP booths.",
		"float", 50.0, 0.0, 100.0, 1.0, "", "instant"))

	# --- Stay Duration & Patience ------------------------------------------------
	params.append(_p("stay_randomness_pct", "stay", "Stay duration randomness", "Random variation around the segment stay duration.",
		"float", 35.0, 0.0, 100.0, 1.0, "%", "new_group"))
	params.append(_p("waiting_time_randomness_pct", "stay", "Waiting time randomness", "Random variation around the segment patience range.",
		"float", 50.0, 0.0, 100.0, 1.0, "%", "new_group"))
	params.append(_p("additional_order_chance_pct", "stay", "Additional order chance per interval", "Chance for a group to place another order when the repeat interval elapses.",
		"float", 20.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("satisfaction_loss_while_waiting", "stay", "Satisfaction loss while waiting", "Satisfaction lost per simulated minute spent waiting.",
		"float", 0.2, 0.0, 5.0, 0.05, "/min", "instant"))
	params.append(_p("leave_after_patience_chance_pct", "stay", "Chance to leave after patience threshold", "Per-check probability to abandon the queue once patience is exhausted.",
		"float", 50.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("repeat_order_base_interval_sec", "stay", "Base repeat order interval", "Average simulated seconds between order attempts by a seated group.",
		"float", 90.0, 30.0, 900.0, 10.0, "s", "instant"))
	params.append(_p("repeat_order_interval_randomness_pct", "stay", "Repeat order interval randomness", "Random variation of the repeat order interval.",
		"float", 30.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("first_order_delay_sec", "stay", "First order delay", "Delay after seating before the first order request.",
		"float", 5.0, 5.0, 120.0, 1.0, "s", "instant"))
	params.append(_p("satisfaction_gain_on_paid_order", "stay", "Satisfaction gain on paid order", "Satisfaction gained by a group when an order is paid.",
		"float", 0.05, 0.0, 1.0, 0.01, "", "instant"))
	params.append(_p("patience_check_interval_sec", "stay", "Patience check interval", "How often a group past its patience threshold rolls to leave.",
		"float", 2.0, 0.5, 10.0, 0.5, "s", "instant"))
	params.append(_p("happy_departure_satisfaction_threshold", "stay", "Happy departure satisfaction threshold", "Satisfaction at or above this value counts as a happy departure.",
		"float", 0.5, 0.0, 1.0, 0.05, "", "instant"))

	# --- Seating & Shared Tables -------------------------------------------------
	params.append(_p("wealth_influence_pct", "seating", "Wealth influence on seating", "How much guest wealth affects seating suitability.",
		"float", 35.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("group_size_influence_pct", "seating", "Group size influence", "How much group size / capacity fit affects seating suitability.",
		"float", 30.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("music_quality_influence_pct", "seating", "Music / venue quality influence", "How much music and venue quality affect seating suitability.",
		"float", 20.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("distance_influence_pct", "seating", "Distance influence", "How much distance affects seating suitability.",
		"float", 15.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("seating_randomness_pct", "seating", "Seating randomness strength", "Random swing applied to every seating candidate score.",
		"float", 50.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("prefer_separate_table_pct", "seating", "Prefer separate table over sharing", "Penalty applied to already occupied tables when scoring shared seating.",
		"float", 50.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("refuse_vip_if_low_preference_pct", "seating", "Refuse VIP if preference is low", "Strength of VIP refusal for groups with low VIP preference and low wealth.",
		"float", 50.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("stay_at_bar_when_no_preferred_pct", "seating", "Stay at bar when no preferred seat", "Relative chance to remain standing at the bar instead of waiting or leaving.",
		"float", 50.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("leave_when_no_acceptable_pct", "seating", "Leave when no acceptable seat", "Relative chance to leave immediately when no acceptable seat exists.",
		"float", 50.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("shared_table_chance_pct", "seating", "Shared table chance", "Chance that a group is willing to share a partially occupied table. Recommended tuning range: 40-70%.",
		"float", 55.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("bar_standing_capacity", "seating", "Bar standing capacity", "How many guests can stand and order directly at the bar.",
		"int", 10, 1, 30, 1, "persons", "instant"))
	params.append(_p("table_capacity", "seating", "Ordinary table capacity", "Seats per ordinary table placed in the editor.",
		"int", 4, 2, 8, 1, "persons", "instant"))
	params.append(_p("vip_capacity", "seating", "VIP booth capacity", "Seats per VIP booth placed in the editor.",
		"int", 6, 2, 12, 1, "persons", "instant"))

	# --- Service Priority --------------------------------------------------------
	params.append(_p("wealth_priority_weight_pct", "priority", "Wealth priority weight", "Weight of guest wealth in the waitress task score. Weights are normalized.",
		"float", 35.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("waiting_priority_weight_pct", "priority", "Waiting time priority weight", "Weight of accumulated waiting time. Weights are normalized.",
		"float", 30.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("distance_priority_weight_pct", "priority", "Distance priority weight", "Weight of distance to the task. Weights are normalized.",
		"float", 20.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("task_type_priority_weight_pct", "priority", "Task type / readiness weight", "Weight of task readiness (ready delivery vs order request). Weights are normalized.",
		"float", 15.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("priority_randomness_influence_pct", "priority", "Priority randomness influence", "Blend between the deterministic score and a random score. 0 = fully deterministic, 1 = fully random.",
		"float", 70.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("waiting_priority_growth", "priority", "Waiting priority growth", "Growth factor applied to normalized waiting time to prevent starvation.",
		"float", 1.0, 0.1, 5.0, 0.1, "x", "instant"))
	params.append(_p("max_wait_compensation", "priority", "Maximum wait compensation", "Cap for the waiting-time compensation multiplier.",
		"float", 2.0, 1.0, 10.0, 0.1, "x", "instant"))
	params.append(_p("poor_client_patience_bonus_pct", "priority", "Poor client patience bonus", "Extra waiting priority growth for low-wealth guests.",
		"float", 20.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("waiting_normalization_sec", "priority", "Waiting normalization time", "Waiting time that maps to a full normalized waiting component.",
		"float", 240.0, 60.0, 900.0, 10.0, "s", "instant"))

	# --- Bar & Orders ------------------------------------------------------------
	params.append(_p("base_preparation_time_sec", "bar", "Base preparation time", "Base time a bartender needs to prepare one order.",
		"float", 20.0, 5.0, 60.0, 1.0, "s", "instant"))
	params.append(_p("preparation_time_randomness_pct", "bar", "Preparation time randomness", "Random variation of each preparation time.",
		"float", 15.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("bartender_count", "bar", "Number of bartenders", "Bartenders working in parallel.",
		"int", 1, 1, 10, 1, "", "instant"))
	params.append(_p("parallel_slots_per_bartender", "bar", "Parallel slots per bartender", "Orders a single bartender can prepare at the same time.",
		"int", 1, 1, 5, 1, "", "instant"))
	params.append(_p("order_value_multiplier", "bar", "Base order value multiplier", "Global multiplier applied to generated order values.",
		"float", 1.0, 0.1, 5.0, 0.1, "x", "instant"))
	params.append(_p("order_value_randomness_pct", "bar", "Order value randomness", "Random variation of order values.",
		"float", 20.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("order_spend_fraction_pct", "bar", "Order spend fraction of budget", "Share of a guest per-person budget used as the base for one order.",
		"float", 30.0, 5.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("bar_speed_level", "bar", "Bar speed upgrade level", "Bar speed upgrade level reducing preparation time.",
		"int", 0, 0, 10, 1, "", "instant"))
	params.append(_p("bar_speed_per_level_pct", "bar", "Bar speed per level", "Preparation time reduction per bar speed level.",
		"float", 5.0, 0.0, 20.0, 1.0, "%", "instant"))
	params.append(_p("bar_pickup_delay_sec", "bar", "Direct bar pickup delay", "Time a bar customer takes to pick up a ready order before paying.",
		"float", 2.0, 0.0, 15.0, 0.5, "s", "instant"))

	# --- Waitresses & Service Upgrades -------------------------------------------
	params.append(_p("waitress_count", "waitresses", "Number of waitresses", "Global waitress count. Waitresses spawn at the bar and serve tables.",
		"int", 1, 0, 10, 1, "", "instant"))
	params.append(_p("pickup_capacity", "waitresses", "Pickup capacity", "How many tables a waitress may visit to collect orders in one trip.",
		"int", 1, 1, 5, 1, "tables", "instant"))
	params.append(_p("delivery_capacity", "waitresses", "Delivery capacity", "How many ready orders a waitress may carry in one trip.",
		"int", 1, 1, 5, 1, "orders", "instant"))
	params.append(_p("service_experience_level", "waitresses", "Service experience level", "Waitress experience level. Level 2 resumes task selection immediately after returning to the bar.",
		"int", 1, 1, 5, 1, "", "instant"))
	params.append(_p("waitress_movement_speed_pct", "waitresses", "Waitress movement speed", "Movement speed multiplier for waitresses.",
		"float", 100.0, 25.0, 300.0, 5.0, "%", "instant"))
	params.append(_p("interaction_time_sec", "waitresses", "Interaction time per table", "Time spent taking an order, delivering it or registering it at the bar.",
		"float", 3.0, 0.5, 15.0, 0.5, "s", "instant"))
	params.append(_p("service_task_randomness_pct", "waitresses", "Service task randomness", "Additional random jitter applied to waitress task scoring.",
		"float", 70.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("enable_level2_post_delivery_collection", "waitresses", "Enable Level 2 instant task selection", "When experience is at least 2, the waitress selects her next task immediately after returning to the bar.",
		"bool", true, false, true, 1.0, "", "instant"))

	# --- DJ & Soundtrack ---------------------------------------------------------
	params.append(_p("dj_purchased", "dj", "DJ purchased", "Enables the DJ system. While off, no DJ upgrade or soundtrack effects apply.",
		"bool", false, false, true, 1.0, "", "instant"))
	params.append(_p("sound_system_level", "dj", "Sound system level", "DJ sound system upgrade level.",
		"int", 0, 0, 10, 1, "", "instant"))
	params.append(_p("dj_equipment_level", "dj", "DJ equipment level", "DJ equipment upgrade level.",
		"int", 0, 0, 10, 1, "", "instant"))
	params.append(_p("dj_experience_level", "dj", "DJ experience level", "DJ performer experience level.",
		"int", 0, 0, 10, 1, "", "instant"))
	params.append(_p("available_soundtrack_count", "dj", "Available soundtrack count", "Base soundtrack library size. Upgrade levels increase the effective size.",
		"int", 1, 1, 50, 1, "tracks", "instant"))
	params.append(_p("track_rotation_interval_min", "dj", "Track rotation interval", "Base simulated minutes between track changes. Upgrades shorten it.",
		"float", 10.0, 1.0, 30.0, 1.0, "min", "instant"))
	params.append(_p("music_quality_influence_stay_pct", "dj", "Music quality influence on stay", "Maximum stay duration bonus from music quality. Popularity is not part of this.",
		"float", 10.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("music_quality_influence_visit_pct", "dj", "Music quality influence on visit appeal", "Maximum visit probability bonus from music quality.",
		"float", 10.0, 0.0, 100.0, 1.0, "%", "instant"))

	# --- Economy -----------------------------------------------------------------
	params.append(_p("starting_money", "economy", "Starting money", "Cash available when the simulation resets.",
		"float", 0.0, 0.0, 100000.0, 1.0, "$", "reset"))
	params.append(_p("base_upgrade_cost_multiplier", "economy", "Base upgrade cost multiplier", "Global multiplier applied to every progression upgrade price.",
		"float", 1.0, 0.1, 10.0, 0.1, "x", "instant"))
	params.append(_p("upgrade_cost_growth", "economy", "Upgrade cost growth", "Price growth applied per already owned upgrade of the same type.",
		"float", 1.25, 1.0, 3.0, 0.05, "x", "instant"))
	params.append(_p("menu_level", "economy", "Menu level", "Menu upgrade level. Raises order revenue and venue quality.",
		"int", 0, 0, 10, 1, "", "instant"))
	params.append(_p("menu_budget_influence_pct", "economy", "Menu budget influence", "How much the menu level increases order values.",
		"float", 10.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("revenue_randomness_pct", "economy", "Revenue randomness", "Random variation applied to paid order values.",
		"float", 15.0, 0.0, 100.0, 1.0, "%", "instant"))
	params.append(_p("revenue_display_interval_sec", "economy", "Revenue display interval", "How often the economy UI counters refresh.",
		"float", 1.0, 0.1, 10.0, 0.1, "s", "instant"))

	# --- Progression upgrades ----------------------------------------------------
	params.append(_p("upgrade_table_cost", "economy", "Table upgrade base cost", "Base price of the first ordinary table bought from the Upgrades panel.",
		"float", 10.0, 0.0, 10000.0, 1.0, "$", "instant"))
	params.append(_p("max_ordinary_tables", "economy", "Maximum ordinary tables", "Upper bound of ordinary tables the player can buy at the static table slots.",
		"int", 4, 1, 12, 1, "tables", "instant"))
	params.append(_p("upgrade_vip_cost", "economy", "VIP booth upgrade base cost", "Base price of the first VIP booth bought from the Upgrades panel.",
		"float", 100.0, 0.0, 10000.0, 5.0, "$", "instant"))
	params.append(_p("max_vip_booths", "economy", "Maximum VIP booths", "Upper bound of VIP booths the player can buy at the static VIP slots.",
		"int", 2, 0, 6, 1, "booths", "instant"))
	params.append(_p("upgrade_dj_cost", "economy", "DJ booth upgrade cost", "Price of the DJ booth bought from the Upgrades panel. Also enables the DJ system.",
		"float", 250.0, 0.0, 10000.0, 10.0, "$", "instant"))

	# --- Navigation & Layout -----------------------------------------------------
	params.append(_p("grid_cell_size_px", "navigation", "Navigation grid cell size", "Pixel size of one navigation cell. Applied when the layout is rebuilt.",
		"int", 32, 8, 64, 1, "px", "reset"))
	params.append(_p("venue_width_cells", "navigation", "Venue width", "Venue width in navigation cells. Applied when the layout is rebuilt.",
		"int", 34, 16, 80, 1, "cells", "reset"))
	params.append(_p("venue_height_cells", "navigation", "Venue height", "Venue height in navigation cells. Applied when the layout is rebuilt.",
		"int", 20, 12, 50, 1, "cells", "reset"))
	params.append(_p("movement_speed_multiplier", "navigation", "Movement speed multiplier", "Global movement speed multiplier for guests and staff.",
		"float", 1.0, 0.25, 3.0, 0.05, "x", "instant"))
	params.append(_p("guest_speed_px", "navigation", "Guest walking speed", "Base guest movement speed in pixels per simulated second.",
		"float", 60.0, 10.0, 200.0, 5.0, "px/s", "instant"))
	params.append(_p("waitress_base_speed_px", "navigation", "Waitress walking speed", "Base waitress movement speed in pixels per simulated second.",
		"float", 90.0, 20.0, 300.0, 5.0, "px/s", "instant"))
	params.append(_p("path_recalc_interval_sec", "navigation", "Path recalculation interval", "Minimum interval between path recalculations for a blocked entity.",
		"float", 1.0, 0.1, 5.0, 0.1, "s", "instant"))
	params.append(_p("obstacle_clearance_cells", "navigation", "Obstacle clearance", "Extra blocked cells around venue objects. Access points stay walkable.",
		"int", 1, 0, 3, 1, "cells", "instant"))
	params.append(_p("entry_walk_cells", "navigation", "Entry walk distance", "Cells a newly arrived group walks inside before looking for a seat.",
		"int", 4, 0, 10, 1, "cells", "instant"))
	params.append(_p("route_debug_visualization", "navigation", "Route debug visualization", "Draw guest and waitress routes on the canvas.",
		"bool", true, false, true, 1.0, "", "instant"))
	params.append(_p("allow_diagonal_movement", "navigation", "Allow diagonal movement", "Use A* diagonal movement where both orthogonal neighbours are walkable.",
		"bool", true, false, true, 1.0, "", "instant"))
	params.append(_p("show_navigation_grid", "navigation", "Show navigation grid", "Draw the navigation grid and blocked cells.",
		"bool", true, false, true, 1.0, "", "instant"))

	# --- Debug & Telemetry -------------------------------------------------------
	params.append(_p("log_enabled", "debug", "Decision logging enabled", "Record simulation decisions in the event log.",
		"bool", true, false, true, 1.0, "", "instant"))
	params.append(_p("log_max_entries", "debug", "Maximum log entries", "Maximum number of decision log entries kept in memory.",
		"int", 500, 50, 5000, 10, "entries", "instant"))
	params.append(_p("telemetry_update_interval_sec", "debug", "Telemetry refresh interval", "How often live statistics are recomputed.",
		"float", 0.5, 0.1, 5.0, 0.1, "s", "instant"))
	params.append(_p("show_access_points", "debug", "Show access points", "Draw object access points in the venue canvas (debug only).",
		"bool", false, false, true, 1.0, "", "instant"))

	return params
