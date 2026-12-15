class_name UpgradeCatalog
extends RefCounted

## Data-driven player upgrade catalog for the game mode. It only describes
## categories, upgrades, prices and unlock requirements. GameProgression
## applies the actual effects to the simulation configuration.

const CATEGORY_ORDER: Array[String] = ["bar", "menu", "service", "tables", "vip", "dj", "promo"]

const CATEGORIES := {
	"bar": {
		"name": "Bar",
		"hint": "More hands, faster shakers and room to stand at the bar.",
	},
	"menu": {
		"name": "Menu",
		"hint": "A richer menu raises order values and brings in better guests.",
	},
	"service": {
		"name": "Service",
		"hint": "Waitresses take orders from tables and deliver drinks from the bar.",
	},
	"tables": {
		"name": "Tables",
		"hint": "Ordinary tables seat guests and unlock the waitress service.",
	},
	"vip": {
		"name": "VIP",
		"hint": "VIP booths for wealthy guests with the deepest wallets.",
	},
	"dj": {
		"name": "DJ",
		"hint": "Music lifts the whole club: more visits, longer stays, happier guests.",
	},
	"promo": {
		"name": "Promo",
		"hint": "Marketing, extra floor space and hype to grow the crowd.",
	},
}

const UPGRADES := {
	# --- Bar -----------------------------------------------------------------
	"bar_bartenders": {
		"category": "bar",
		"name": "Bartenders",
		"description": "One more bartender prepares orders in parallel.",
		"effect_text": "+1 bartender",
		"max_level": 4,
		"base_cost": 80.0,
		"cost_growth": 2.0,
		"requires": "",
		"requires_text": "",
	},
	"bar_speed": {
		"category": "bar",
		"name": "Shaker Speed",
		"description": "Faster preparation for every order the bar handles.",
		"effect_text": "+1 bar speed level",
		"max_level": 8,
		"base_cost": 60.0,
		"cost_growth": 1.75,
		"requires": "",
		"requires_text": "",
	},
	"bar_capacity": {
		"category": "bar",
		"name": "Bar Space",
		"description": "More guests can stand at the bar and order directly.",
		"effect_text": "+4 standing spots",
		"max_level": 5,
		"base_cost": 100.0,
		"cost_growth": 1.8,
		"requires": "",
		"requires_text": "",
	},

	# --- Menu ----------------------------------------------------------------
	"menu_alcohol": {
		"category": "menu",
		"name": "Alcohol Menu",
		"description": "Stronger drinks raise the value of every order.",
		"effect_text": "+5% order value",
		"max_level": 5,
		"base_cost": 150.0,
		"cost_growth": 1.8,
		"requires": "",
		"requires_text": "",
	},
	"menu_food": {
		"category": "menu",
		"name": "Food Menu",
		"description": "A kitchen menu attracts wealthier guests and raises revenue.",
		"effect_text": "+1 menu level",
		"max_level": 5,
		"base_cost": 200.0,
		"cost_growth": 1.9,
		"requires": "",
		"requires_text": "",
	},
	"menu_cocktails": {
		"category": "menu",
		"name": "Cocktails",
		"description": "Signature cocktails make guests order again sooner.",
		"effect_text": "+3% repeat order chance",
		"max_level": 5,
		"base_cost": 150.0,
		"cost_growth": 1.8,
		"requires": "",
		"requires_text": "",
	},

	# --- Service -------------------------------------------------------------
	"service_waitress": {
		"category": "service",
		"name": "Hire Waitress",
		"description": "One more waitress serves tables in parallel.",
		"effect_text": "+1 waitress",
		"max_level": 4,
		"base_cost": 250.0,
		"cost_growth": 2.0,
		"requires": "service_unlock",
		"requires_text": "Buy an ordinary table first.",
	},
	"service_pickup": {
		"category": "service",
		"name": "Order Pickup",
		"description": "A waitress can collect orders from more tables per trip.",
		"effect_text": "+1 pickup capacity",
		"max_level": 4,
		"base_cost": 300.0,
		"cost_growth": 1.9,
		"requires": "service_unlock",
		"requires_text": "Buy an ordinary table first.",
	},
	"service_delivery": {
		"category": "service",
		"name": "Order Delivery",
		"description": "A waitress can carry more ready orders per trip.",
		"effect_text": "+1 delivery capacity",
		"max_level": 4,
		"base_cost": 300.0,
		"cost_growth": 1.9,
		"requires": "service_unlock",
		"requires_text": "Buy an ordinary table first.",
	},
	"service_experience": {
		"category": "service",
		"name": "Service Experience",
		"description": "Experienced staff chain deliveries and new orders in one route.",
		"effect_text": "+1 experience level",
		"max_level": 4,
		"base_cost": 450.0,
		"cost_growth": 2.0,
		"requires": "service_unlock",
		"requires_text": "Buy an ordinary table first.",
	},
	"service_speed": {
		"category": "service",
		"name": "Staff Speed",
		"description": "Waitresses move faster between the bar and the tables.",
		"effect_text": "+25% movement speed",
		"max_level": 5,
		"base_cost": 200.0,
		"cost_growth": 1.8,
		"requires": "service_unlock",
		"requires_text": "Buy an ordinary table first.",
	},

	# --- Tables --------------------------------------------------------------
	"table": {
		"category": "tables",
		"name": "Ordinary Table",
		"description": "Adds a table where seated guests order through the waitress.",
		"effect_text": "+1 table",
		"max_level": 0,
		"base_cost": 0.0,
		"cost_growth": 0.0,
		"requires": "",
		"requires_text": "",
	},
	"table_capacity": {
		"category": "tables",
		"name": "Table Seats",
		"description": "Every ordinary table seats one more guest.",
		"effect_text": "+1 seat per table",
		"max_level": 3,
		"base_cost": 300.0,
		"cost_growth": 1.9,
		"requires": "table",
		"requires_text": "Buy an ordinary table first.",
	},

	# --- VIP -----------------------------------------------------------------
	"vip": {
		"category": "vip",
		"name": "VIP Booth",
		"description": "Adds a VIP booth for wealthy guests with a high budget.",
		"effect_text": "+1 VIP booth",
		"max_level": 0,
		"base_cost": 0.0,
		"cost_growth": 0.0,
		"requires": "",
		"requires_text": "",
	},
	"vip_capacity": {
		"category": "vip",
		"name": "VIP Seating",
		"description": "Every VIP booth fits two more guests.",
		"effect_text": "+2 VIP seats",
		"max_level": 4,
		"base_cost": 400.0,
		"cost_growth": 1.9,
		"requires": "vip",
		"requires_text": "Buy a VIP booth first.",
	},

	# --- DJ ------------------------------------------------------------------
	"dj": {
		"category": "dj",
		"name": "DJ Booth",
		"description": "Unlocks the DJ system and the whole music upgrade line.",
		"effect_text": "Unlocks DJ upgrades",
		"max_level": 1,
		"base_cost": 0.0,
		"cost_growth": 0.0,
		"requires": "",
		"requires_text": "",
	},
	"dj_sound": {
		"category": "dj",
		"name": "Sound System",
		"description": "Bigger speakers raise music quality across the club.",
		"effect_text": "+1 sound level",
		"max_level": 6,
		"base_cost": 300.0,
		"cost_growth": 1.8,
		"requires": "dj",
		"requires_text": "Buy the DJ booth first.",
	},
	"dj_equipment": {
		"category": "dj",
		"name": "DJ Equipment",
		"description": "Better decks give the DJ more room to work the crowd.",
		"effect_text": "+1 equipment level",
		"max_level": 6,
		"base_cost": 350.0,
		"cost_growth": 1.8,
		"requires": "dj",
		"requires_text": "Buy the DJ booth first.",
	},
	"dj_experience": {
		"category": "dj",
		"name": "DJ Experience",
		"description": "A seasoned DJ reads the floor and keeps guests dancing.",
		"effect_text": "+1 experience level",
		"max_level": 6,
		"base_cost": 400.0,
		"cost_growth": 1.9,
		"requires": "dj",
		"requires_text": "Buy the DJ booth first.",
	},
	"dj_library": {
		"category": "dj",
		"name": "Soundtrack Library",
		"description": "More tracks in rotation keeps the night from repeating.",
		"effect_text": "+1 soundtrack",
		"max_level": 6,
		"base_cost": 250.0,
		"cost_growth": 1.8,
		"requires": "dj",
		"requires_text": "Buy the DJ booth first.",
	},
	"dj_rotation": {
		"category": "dj",
		"name": "Track Rotation",
		"description": "Tracks change more often, keeping the energy high.",
		"effect_text": "-1.5 min rotation",
		"max_level": 5,
		"base_cost": 200.0,
		"cost_growth": 1.8,
		"requires": "dj",
		"requires_text": "Buy the DJ booth first.",
	},

	# --- Promo ---------------------------------------------------------------
	"promo_ads": {
		"category": "promo",
		"name": "Street Flyers",
		"description": "More people hear about the club and decide to walk in.",
		"effect_text": "+3% visit chance",
		"max_level": 5,
		"base_cost": 150.0,
		"cost_growth": 1.8,
		"requires": "",
		"requires_text": "",
	},
	"promo_capacity": {
		"category": "promo",
		"name": "Expand the Floor",
		"description": "More guests fit inside at the same time.",
		"effect_text": "+10 guest capacity",
		"max_level": 4,
		"base_cost": 250.0,
		"cost_growth": 1.8,
		"requires": "",
		"requires_text": "",
	},
	"promo_hype": {
		"category": "promo",
		"name": "Invite Influencers",
		"description": "Special guests show up more often. They spend big, but they are picky.",
		"effect_text": "+1% special guest chance",
		"max_level": 5,
		"base_cost": 350.0,
		"cost_growth": 1.9,
		"requires": "",
		"requires_text": "",
	},
}


static func get_definition(upgrade_id: String) -> Dictionary:
	return UPGRADES.get(upgrade_id, {})


static func has_upgrade(upgrade_id: String) -> bool:
	return UPGRADES.has(upgrade_id)


static func get_category(category_id: String) -> Dictionary:
	return CATEGORIES.get(category_id, {})


static func get_category_upgrades(category_id: String) -> Array[String]:
	var result: Array[String] = []
	for upgrade_id in UPGRADES:
		var definition: Dictionary = UPGRADES[upgrade_id]
		if str(definition["category"]) == category_id:
			result.append(str(upgrade_id))
	return result


static func is_furniture(upgrade_id: String) -> bool:
	return upgrade_id == "table" or upgrade_id == "vip" or upgrade_id == "dj"


static func cost_for(upgrade_id: String, level: int) -> float:
	var definition := get_definition(upgrade_id)
	if definition.is_empty() or is_furniture(upgrade_id):
		return 0.0
	return snappedf(float(definition["base_cost"]) * pow(float(definition["cost_growth"]), maxi(0, level)), 0.01)
