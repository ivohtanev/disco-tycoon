class_name UiIcons
extends RefCounted

## Central icon lookup for the UI. Icons are white-stroke SVGs so they can be
## tinted with modulate.

const ICON_DIR := "res://assets/icons/ui/"

static var _cache: Dictionary[String, Texture2D] = {}


static func get_icon(icon_id: String) -> Texture2D:
	if _cache.has(icon_id):
		return _cache[icon_id]
	var path := ICON_DIR + icon_id + ".svg"
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	_cache[icon_id] = texture
	return texture


static func make_icon(icon_id: String, size: float = 18.0, tint: Color = Color.WHITE) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = get_icon(icon_id)
	rect.custom_minimum_size = Vector2(size, size)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.modulate = tint
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func make_button(icon_id: String, tooltip: String, callback: Callable,
		size: float = 20.0, tint: Color = Color.WHITE) -> Button:
	var button := Button.new()
	button.icon = get_icon(icon_id)
	button.tooltip_text = tooltip
	button.flat = true
	button.custom_minimum_size = Vector2(40, 36)
	button.expand_icon = true
	button.modulate = tint
	button.pressed.connect(callback)
	return button
