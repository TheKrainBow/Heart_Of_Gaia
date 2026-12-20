extends Node3D
## Visual root of a hero: starts the idle loop. Gameplay states come later.

@export var idle_animation: StringName = &"Idle"


func _ready() -> void:
	var player := find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null:
		player.play(idle_animation)
