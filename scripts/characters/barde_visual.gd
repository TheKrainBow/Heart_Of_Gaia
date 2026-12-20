extends "res://scripts/characters/hero_visual.gd"
## Barde (drum). Left click: one stroke of the stick on the drum.
## Right click only shows the reticle (the player handles it).
## TODO(lock-on): Shift while aiming locks the entity under the reticle.

## Emitted when the stick touches the drum head.
signal drum_hit

## Timings of the DrumHit animation, in seconds (used by the animation builder too).
const DRUM_HIT_LENGTH := 0.4
## Moment the stick touches the drum head; the rhythm code will align it on the beat.
const HIT_TIME := 0.17

var _stroke_time := -1.0


func _process(delta: float) -> void:
	super(delta)
	if _stroke_time < 0.0:
		return
	var before := _stroke_time
	_stroke_time += delta
	if before < HIT_TIME and _stroke_time >= HIT_TIME:
		drum_hit.emit()
	if _stroke_time >= DRUM_HIT_LENGTH:
		_stroke_time = -1.0


func primary_action() -> void:
	if _stroke_time >= 0.0:
		return
	_stroke_time = 0.0
	_play_gesture("DrumHit")


func _gesture_names() -> PackedStringArray:
	return PackedStringArray(["DrumHit"])
