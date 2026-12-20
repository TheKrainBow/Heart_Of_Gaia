extends Node3D
## Visual root of a hero. Plays looping locomotion (Idle / Walk) and one-shot
## actions (Action, Hit), returning to locomotion when a one-shot ends.

@export var idle_animation: StringName = &"Idle"
@export var walk_animation: StringName = &"Walk"

var _player: AnimationPlayer
var _busy := false
var _moving := false


func _ready() -> void:
	_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player == null:
		push_warning("hero_visual: no AnimationPlayer under %s" % name)
		return
	_player.animation_finished.connect(_on_animation_finished)
	_player.play(idle_animation)


## Switches between Walk and Idle. Ignored while a one-shot is playing.
func set_moving(is_moving: bool) -> void:
	_moving = is_moving
	if _busy or _player == null:
		return
	var wanted := walk_animation if is_moving else idle_animation
	if _player.current_animation != wanted:
		_player.play(wanted)


## Plays a non-looping animation once, then goes back to locomotion.
func play_one_shot(anim_name: StringName) -> void:
	if _player == null or not _player.has_animation(anim_name):
		return
	_busy = true
	_player.play(anim_name)


func _on_animation_finished(_anim_name: StringName) -> void:
	_busy = false
	set_moving(_moving)
