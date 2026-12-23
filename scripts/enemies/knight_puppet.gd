extends "res://scripts/enemies/knight_base.gd"
## A knight as a client sees it in an online game: the server decides everything (see
## knight.gd), this one shows it. It follows the snapshots of the server (place, state, life
## points), plays the swings, the pulses and the drum on the clock of the server, and judges the
## parries of the local Gardien at once, for the feedback only ("Parfait!", the rebound): the
## server judges them again, for good.

## How fast (1/s) the knight catches up with the place the server gave it.
const FOLLOW := 14.0
const TURN := 12.0
const GROUND := 0.05

var _goal := Vector3.ZERO
var _target_yaw := 0.0
var _placed := false
var _speed := 0.0
## The player (id) the server says this knight fights.
var _target_id := 0


func _ready() -> void:
	role = Role.PUPPET
	super()
	# The server moves the knights: this body moves nothing itself (mask 0), but stays solid
	# (layer 2) so that the arrows hit it and stick in it.
	remove_from_group(&"enemy")
	collision_mask = 0


func _process(delta: float) -> void:
	super(delta)
	if _state == &"dead":
		return
	_watch(_nearest_hero())
	var before := position
	position = position.lerp(_goal, 1.0 - exp(-FOLLOW * delta))
	rotation.y = lerp_angle(rotation.y, _target_yaw, 1.0 - exp(-TURN * delta))
	var moved := Vector2(position.x - before.x, position.z - before.z).length()
	_speed = lerpf(_speed, moved / maxf(delta, 0.0001), 1.0 - exp(-10.0 * delta))
	if not _busy:
		if _speed > 0.4:
			_play(&"Walk", clampf(_speed / 1.4, 0.6, 3.6))
		else:
			_play(&"Idle")


## What the server says of this knight: [x, z, yaw, state, hp, time of the red pulse] (see
## knight.gd, snapshot()).
func apply_snapshot(data: Array) -> void:
	if data.size() < 7:
		return
	_target_id = int(data[6])
	_goal = Vector3(float(data[0]), GROUND, float(data[1]))
	_target_yaw = float(data[2])
	if not _placed:
		_placed = true
		position = _goal
		rotation.y = _target_yaw
	var code := int(data[3])
	if code < 0 or code >= STATES.size():
		return
	var state: StringName = STATES[code]
	var life := int(data[4])
	if life < hp:
		JudgementPopup.of(get_parent()).show_text("Touché!", HIT_COLOR)
		Audio.play(&"arrow_impact")
	if life != hp:
		set_hp(life)
	var warn := float(data[5])
	if state in [&"windup", &"attack"] and not is_equal_approx(warn, _warn_time):
		# A new series: told once, and not when it is long past (a player who just arrived).
		_warn_time = warn
		if _clock < warn + 1.5:
			_setup_series(warn)
	if state != _state:
		_enter(state)


## The knight is in a new state, said by the server.
func _enter(state: StringName) -> void:
	var before := _state
	_state = state
	match state:
		&"taunt":
			_busy = true
			_play(&"Taunt", 1.0, true)
		&"windup", &"attack":
			_busy = true
			if before not in [&"windup", &"attack"]:
				_play(&"Idle")
		&"stun":
			_busy = true
			var length := STUN_STEPS * Conductor.beat_duration() / 4.0
			_play(&"Hit", STUN_CLIP_LENGTH / length, true)
		&"dead":
			_die()
		_:
			_busy = false


## The player sees the same kindness as the server gives: half its ping, up to a limit.
func _forgive() -> float:
	return minf(Net.BASE_FORGIVENESS + Net.lag_of(), Net.MAX_FORGIVENESS)


func _is_my_target() -> bool:
	return _target_id == Net.my_id()


func _die() -> void:
	_busy = true
	_state = &"dead"
	remove_from_group(&"enemy")
	collision_layer = 0
	_shape.set_deferred("disabled", true)
	_play_death()
	get_tree().create_timer(CORPSE_TIME).timeout.connect(queue_free)


func _update_attack() -> void:
	if _state not in [&"windup", &"attack"] or _hits.is_empty():
		return
	_sound_pulses()
	var hit_at := FAST_HIT_AT if _hits.size() > 1 else ATTACK_HIT_AT
	if _clip_index < _hits.size() and _clock >= _hits[_clip_index] - hit_at:
		_clip_index += 1
		_play_swing()
	if _hit_index < _clip_index and _clock >= _hits[_hit_index]:
		var last := _hit_index == _hits.size() - 1
		_blocked = _blocked_hits[_hit_index]
		_hit_index += 1
		if _blocked:
			_deflect(last and not _blocked_hits.has(false))
