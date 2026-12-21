extends "res://scripts/characters/hero_visual.gd"
## Gardien. Left click: parry, the hero braces behind the planted shield (wide
## stance, whole body behind it) for a short, fixed window, nearly rooted to the
## spot; the guard cannot be held, so parries must be timed.
## Right click only shows the reticle (the player handles it).
## TODO(lock-on): Shift while aiming locks the enemy under the reticle.

## Emitted when the shield is planted and starts to protect.
signal guard_raised

## Emitted when a parry starts (the click), before the shield is planted.
signal parry_started

## Timings of the Parry animation, in seconds (used by the animation builder too).
const PARRY_LENGTH := 0.7
## The shield covers the hero between these two times.
const PARRY_GUARD_FROM := 0.07
const PARRY_GUARD_TO := 0.45

## Time after a parry ends before the next one can start.
@export var parry_cooldown: float = 0.15
## Move speed factor while parrying: the stance is planted.
@export var parry_move_scale: float = 0.15

## Seconds since the current parry started; negative when not parrying.
var _parry_time := -1.0
var _cooldown_left := 0.0


func _process(delta: float) -> void:
	super(delta)
	if _parry_time >= 0.0:
		var before := _parry_time
		_parry_time += delta
		if before < PARRY_GUARD_FROM and _parry_time >= PARRY_GUARD_FROM:
			guard_raised.emit()
		if _parry_time >= PARRY_LENGTH:
			_parry_time = -1.0
			_cooldown_left = parry_cooldown
	elif _cooldown_left > 0.0:
		_cooldown_left -= delta


func primary_action() -> void:
	if _parry_time >= 0.0 or _cooldown_left > 0.0:
		return
	_parry_time = 0.0
	_play_gesture("Parry")
	parry_started.emit()


## A perfect parry frees the shield at once: the animation is cut and the next click starts
## a new parry right away, at any pace.
func reset_parry() -> void:
	_parry_time = -1.0
	_cooldown_left = 0.0
	if _has_gestures:
		_tree.set("parameters/gesture/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


## True while the shield actually protects (for the future damage code).
func is_guarding() -> bool:
	return _parry_time >= PARRY_GUARD_FROM and _parry_time <= PARRY_GUARD_TO


func is_parrying() -> bool:
	return _parry_time >= 0.0


func move_speed_scale() -> float:
	return parry_move_scale if is_parrying() else 1.0


func _gestures_full_body() -> bool:
	return true


func _gesture_names() -> PackedStringArray:
	return PackedStringArray(["Parry"])
