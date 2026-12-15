class_name MainMenuController
extends Control

## Entry screen: choose the playable game prototype or the Developer Mode
## balance sandbox.

func _ready() -> void:
	theme = NeonTheme.build()
	$Center/MenuBox/PlayButton.pressed.connect(_on_play_pressed)
	$Center/MenuBox/DeveloperButton.pressed.connect(_on_developer_pressed)
	$Center/MenuBox/QuitButton.pressed.connect(_on_quit_pressed)


func _on_play_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/game/GameMain.tscn")


func _on_developer_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/developer/DeveloperMain.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()
