class_name UpgradeCatalog
extends RefCounted

## Data-driven player upgrade catalog for the game mode. It only describes
## categories, upgrades, prices and unlock requirements. GameProgression
## applies the actual effects to the simulation configuration.

const CATEGORY_ORDER: Array[String] = ["bar", "menu", "service", "tables", "vip", "dj", "lights", "promo"]

const CATEGORIES := {
	"bar": {
		"name": "Bar",
		"hint": "More hands, faster shakers and room to stand at the bar.",
	},
	"menu": {
		"name": "Menu",
		"hint": "A richer menu raises payment values and brings in better guests.",
	},
	"service": {
		"name": "Service",
		"hint": "Faster and more valuable payments from seated guests.",
	},
	"tables": {
		"name": "Tables",
		"hint": "Ordinary tables seat guests and unlock payment upgrades.",
	},
	"vip": {
		"name": "VIP",
		"hint": "VIP booths for wealthy guests with the deepest wallets.",
	},
	"dj": {
		"name": "DJ",
		"hint": "Music lifts the whole club: more visits, longer stays, happier guests.",
	},
	"lights": {
		"name": "Lights",
		"hint": "Roaming disco lights that cycle colors and shapes across the whole floor.",
	},
	"promo": {
		"name": "Promo",
		"hint": "Marketing, extra floor space and hype to grow the crowd.",
	},
}

const UPGRADES := {
	# --- Bar -----------------------------------------------------------------
	"bar_capacity": {
		"category": "bar",
		"name": "Bar Space",
		"description": "More guests can stand at the bar.",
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
		"description": "Premium drinks raise the value of every guest payment.",
		"effect_text": "+5% payment value",
		"max_level": 5,
		"base_cost": 150.0,
		"cost_growth": 1.8,
		"requires": "",
		"requires_text": "",
	},
	"menu_food": {
		"category": "menu",
		"name": "Food Menu",
		"description": "A kitchen menu raises venue quality and attracts wealthier guests.",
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
		"description": "Consistent cocktails smooth out the nightly income.",
		"effect_text": "-3% payment randomness",
		"max_level": 5,
		"base_cost": 150.0,
		"cost_growth": 1.8,
		"requires": "",
		"requires_text": "",
	},

	# --- Service -------------------------------------------------------------
	"service_interval": {
		"category": "service",
		"name": "Faster Payments",
		"description": "Guests settle their tab more often.",
		"effect_text": "-0.5 s payment interval",
		"max_level": 8,
		"base_cost": 250.0,
		"cost_growth": 1.9,
		"requires": "table",
		"requires_text": "Buy an ordinary table first.",
	},
	"service_value": {
		"category": "service",
		"name": "Bigger Tips",
		"description": "Every payment brings a little more.",
		"effect_text": "+10% payment value",
		"max_level": 6,
		"base_cost": 300.0,
		"cost_growth": 1.9,
		"requires": "table",
		"requires_text": "Buy an ordinary table first.",
	},
	"service_regulars": {
		"category": "service",
		"name": "Regulars",
		"description": "Loyal guests pay more predictably.",
		"effect_text": "-5% payment randomness",
		"max_level": 5,
		"base_cost": 200.0,
		"cost_growth": 1.8,
		"requires": "table",
		"requires_text": "Buy an ordinary table first.",
	},

	# --- Tables --------------------------------------------------------------
	"table": {
		"category": "tables",
		"name": "Ordinary Table",
		"description": "Adds a table where seated guests can stay and pay.",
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

	# --- Lights --------------------------------------------------------------
	"disco_lights": {
		"category": "lights",
		"name": "Disco Lights",
		"description": "Installs another roaming light that cycles red, green and blue across the club.",
		"effect_text": "+1 disco light",
		"max_level": 5,
		"base_cost": 150.0,
		"cost_growth": 1.8,
		"requires": "",
		"requires_text": "",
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
