extends Control
## Start screen: pick one of the three heroes, then enter the playground.

const PLAYGROUND_SCENE := "res://scenes/world/playground.tscn"

@onready var _hero_buttons: VBoxContainer = $Center/Panel/Margin/Layout/Heroes


func _ready() -> void:
	for button in _hero_buttons.get_children():
		if button is Button:
			button.pressed.connect(_on_hero_pressed.bind(String(button.name)))


func _on_hero_pressed(hero_name: String) -> void:
	Game.selected_hero = hero_name
	get_tree().change_scene_to_file(PLAYGROUND_SCENE)
