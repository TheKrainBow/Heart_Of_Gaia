extends "res://scripts/characters/hero_visual.gd"
## Archer. Right click (held): takes an arrow from the quiver, nocks it and draws
## (AimDraw), then holds the aim (AimHold). Left click while aiming: releases and
## nocks the next arrow (Shoot). No arrow in hand outside of aiming.
## A click during the draw is kept and fires as soon as the bow is drawn.
## arrow_released is emitted at the release (the start of Shoot): the player
## launches the projectile from arrow_origin().

## The bow string lets go: launch an arrow.
signal arrow_released
## An arrow is nocked: at the start of the draw, and after each shot while aiming.
signal arrow_nocked

## Seconds after the release when the next arrow is nocked (Shoot animation).
const RENOCK_DELAY := 0.45

## Scale of hand_R (the bone of the arrow modelled in the hand) when the arrow is hidden.
const ARROW_HIDDEN_SCALE := 0.001

var _shot_queued := false


func _process(delta: float) -> void:
	super(delta)
	if _shot_queued and _aiming and _upper_state() == "Hold":
		_shot_queued = false
		_shoot()


func primary_action() -> void:
	if not _aiming or _tree == null:
		return
	match _upper_state():
		"Hold":
			_shoot()
		"Draw":
			_shot_queued = true


## Where the arrow leaves: the bow grip (left hand), global position.
func arrow_origin() -> Vector3:
	var hand := _skeleton.find_bone("hand_L") if _skeleton != null else -1
	if hand < 0:
		return global_position + Vector3.UP * 1.4
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(hand).origin


func _shoot() -> void:
	_upper_playback().travel("Shoot")
	arrow_released.emit()
	await get_tree().create_timer(RENOCK_DELAY).timeout
	if _aiming:
		arrow_nocked.emit()


## Current aim state: Draw, Hold or Shoot.
func aim_state() -> String:
	return _upper_state() if _tree != null else ""


func _make_aim_layer() -> AnimationRootNode:
	var machine := AnimationNodeStateMachine.new()
	machine.add_node("Draw", _moves_animation("AimDraw"))
	machine.add_node("Hold", _moves_animation("AimHold"))
	machine.add_node("Shoot", _moves_animation("Shoot"))
	machine.add_transition("Start", "Draw", _make_transition(true, false))
	machine.add_transition("Draw", "Hold", _make_transition(true, true))
	machine.add_transition("Hold", "Shoot", _make_transition(false, false))
	machine.add_transition("Shoot", "Hold", _make_transition(true, true))
	return machine


func _on_aiming_changed(aiming_now: bool) -> void:
	_shot_queued = false
	if aiming_now and _tree != null:
		_upper_playback().start("Draw")
		arrow_nocked.emit()


static func _make_transition(auto: bool, at_end: bool) -> AnimationNodeStateMachineTransition:
	var transition := AnimationNodeStateMachineTransition.new()
	transition.xfade_time = 0.0
	if auto:
		transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	if at_end:
		transition.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	return transition


func _upper_playback() -> AnimationNodeStateMachinePlayback:
	return _tree.get("parameters/aim_layer/playback") as AnimationNodeStateMachinePlayback


func _upper_state() -> String:
	return String(_upper_playback().get_current_node())
