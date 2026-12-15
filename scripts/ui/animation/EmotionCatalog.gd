class_name EmotionCatalog
extends RefCounted

## Data-driven list of visual emotions a seated guest group can show.
## `icons` are filenames in res://assets/icons/people/emotions/.
## `min_wealth` keeps fancier emotions for wealthier segments.

const EMOTIONS := [
	{
		"id": "dance",
		"icons": ["emotion_dance.svg", "emotion_dance_man.svg"],
		"weight": 4.0,
		"min_wealth": 0.0,
	},
	{
		"id": "party",
		"icons": ["emotion_party.svg"],
		"weight": 2.5,
		"min_wealth": 0.0,
	},
	{
		"id": "laugh",
		"icons": ["emotion_laugh.svg"],
		"weight": 2.5,
		"min_wealth": 0.0,
	},
	{
		"id": "love",
		"icons": ["emotion_love.svg"],
		"weight": 2.0,
		"min_wealth": 0.2,
	},
	{
		"id": "toast",
		"icons": ["emotion_toast.svg"],
		"weight": 1.8,
		"min_wealth": 0.45,
	},
	{
		"id": "royal",
		"icons": ["emotion_royal.svg"],
		"weight": 2.5,
		"min_wealth": 0.9,
	},
]


static func eligible(wealth_norm: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for emotion in EMOTIONS:
		if wealth_norm + 0.0001 < float(emotion.get("min_wealth", 0.0)):
			continue
		result.append(emotion)
	if result.is_empty():
		result.append(EMOTIONS[0])
	return result


static func icon_files() -> Array[String]:
	var result: Array[String] = []
	for emotion in EMOTIONS:
		for file_name in emotion.get("icons", []):
			var path := str(file_name)
			if not result.has(path):
				result.append(path)
	return result
