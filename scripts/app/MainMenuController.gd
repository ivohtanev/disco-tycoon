class_name MainMenuController
extends Control

## Entry screen: animated nightclub backdrop with sweeping spotlights,
## pulsing LED dancefloor and floating emoji party icons.

const MENU_BG_SHADER: Shader = preload("res://assets/shaders/menu_bg.gdshader")

var _bg_mat: ShaderMaterial
var _time: float = 0.0
var _title: Label
var _title_accent: Label
var _emoji_nodes: Array[TextureRect] = []


func _ready() -> void:
	theme = NeonTheme.build()
	var bg := $Background as ColorRect
	if bg != null:
		_bg_mat = ShaderMaterial.new()
		_bg_mat.shader = MENU_BG_SHADER
		bg.material = _bg_mat

	_title = get_node_or_null("Center/Card/MenuBox/Title") as Label
	_title_accent = get_node_or_null("Center/Card/MenuBox/TitleAccent") as Label
	_build_emoji_row()

	var play_btn := $Center/Card/MenuBox/PlayButton as Button
	if play_btn != null:
		play_btn.pressed.connect(_on_play_pressed)
		var play_normal := _cta_style(Color(0.06, 0.28, 0.38, 0.96), NeonTheme.CYAN)
		var play_hover := _cta_style(Color(0.09, 0.38, 0.52, 1.0), Color("#67e8f9"))
		play_btn.add_theme_stylebox_override("normal", play_normal)
		play_btn.add_theme_stylebox_override("hover", play_hover)
		play_btn.add_theme_color_override("font_color", Color("#ecfeff"))

	$Center/Card/MenuBox/DeveloperButton.pressed.connect(_on_developer_pressed)
	$Center/Card/MenuBox/QuitButton.pressed.connect(_on_quit_pressed)

	var card := get_node_or_null("Center/Card") as PanelContainer
	if card != null:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.045, 0.05, 0.115, 0.84)
		style.border_color = Color(0.22, 0.78, 0.95, 0.6)
		style.set_border_width_all(2)
		style.set_corner_radius_all(18)
		style.shadow_color = Color(0.08, 0.55, 0.85, 0.25)
		style.shadow_size = 28
		style.content_margin_left = 40
		style.content_margin_right = 40
		style.content_margin_top = 28
		style.content_margin_bottom = 26
		card.add_theme_stylebox_override("panel", style)


func _build_emoji_row() -> void:
	var row := get_node_or_null("Center/Card/MenuBox/EmojiRow") as HBoxContainer
	if row == null:
		return
	var paths := [
		"res://assets/icons/people/emotions/emotion_party.svg",
		"res://assets/icons/people/guests/guest_wealthy.svg",
		"res://assets/icons/people/emotions/emotion_dance.svg",
		"res://assets/icons/people/emotions/emotion_toast.svg",
		"res://assets/icons/people/emotions/emotion_royal.svg",
	]
	for p in paths:
		if not ResourceLoader.exists(p):
			continue
		var tex := load(p) as Texture2D
		if tex == null:
			continue
		var rect := TextureRect.new()
		rect.texture = tex
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.custom_minimum_size = Vector2(36, 36)
		rect.pivot_offset = Vector2(18, 18)
		row.add_child(rect)
		_emoji_nodes.append(rect)


func _process(delta: float) -> void:
	_time += delta
	if _bg_mat != null:
		_bg_mat.set_shader_parameter("u_time", _time)
	if _title != null:
		var pulse := 0.92 + 0.08 * sin(_time * 2.4)
		_title.modulate = Color(pulse, 1.0, 1.0, 1.0)
	if _title_accent != null:
		var pulse2 := 0.92 + 0.08 * cos(_time * 2.4)
		_title_accent.modulate = Color(1.0, pulse2, 1.0, 1.0)
	for i in _emoji_nodes.size():
		var node := _emoji_nodes[i]
		node.rotation = sin(_time * 2.5 + float(i) * 0.9) * 0.12
		var s := 1.0 + 0.08 * sin(_time * 3.2 + float(i) * 1.1)
		node.scale = Vector2(s, s)


func _cta_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	return style


func _on_play_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/game/GameMain.tscn")


func _on_developer_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/developer/DeveloperMain.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()
