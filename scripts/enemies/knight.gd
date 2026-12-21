extends "res://scripts/enemies/knight_base.gd"
## The sim of a knight: what it decides. It stands at its post, taunts a hero who comes
## close, takes its place among the knights around the hero (see _role), strikes to the beat
## of the drum, and loses a life point when the Archer shoots it during the stun that follows
## a series parried perfectly: only the moment of the shot counts, not where the arrow lands.
## Runs on the server (Role.SERVER: the knights of a room fight the heroes of that room; the
## clients only show them, see knight_puppet.gd), or alone in a local game (Role.LOCAL).

## The shot of the Archer that takes a life point must be released from the start of the
## stun to this long (s) after its end (a little slack, for the network).
const SHOT_GRACE := 0.1
## A shot is aimed at a knight when its line passes this close (m) to its body, up to this far.
const AIM_RADIUS := 0.9
const AIM_RANGE := 70.0

## A hero closer than this (m) wakes the knight.
const AGGRO_RANGE := 13.0
## Past this distance (m) from the hero, or from its post, the knight gives up.
const LEASH_RANGE := 28.0
const POST_RANGE := 34.0
const WALK_SPEED := 1.4
const CHASE_SPEED := 5.0
## Ground speed (m/s) the Walk clip looks right at; the clip is scaled to the speed.
const WALK_CLIP_SPEED := 1.4
const ATTACK_RANGE := 4.0
## Length (s) of the Taunt clip: the server has no animation to tell it is over.
const TAUNT_TIME := 1.6
## A knight keeps its target at least this long (s) before it may change.
const RETARGET_TIME := 1.0
const TURN_SPEED := 7.0
const GRAVITY := 25.0

## Surrounding: the MAX_FIGHTERS closest knights stay in fight mode, close to the hero
## (FIGHT_RADIUS), and take turns to strike it; the others circle around it at CIRCLE_RADIUS.
const MAX_FIGHTERS := 4
const FIGHT_RADIUS := 3.2
const CIRCLE_RADIUS := 8.0
const ORBIT_SPEED := 1.7
## Knights closer than this (m) to each other push one another apart.
const SEPARATION := 2.8

## Beats between a strike and the next red pulse: a full silent drum in between.
const REST_BEATS := 2.0
## The hero must be this close (m) for the strike to count.
const STRIKE_REACH := 5.0
## A series called on the server starts at least this long (s) after: its clients get it in time.
const SERVER_LEAD := 0.25

## How long (s) after its time a strike is settled: on the server, a parry started just
## before it arrives just after it (plus the lag of the hero, see _grace()).
var hit_grace := 0.0
## How far ahead (s) a series is announced: on the server, the clients must get it in time.
var _lead := 0.0
var _post := Vector3.ZERO
var _next_warn := 0.0
var _stun_until := -10.0
var _taunt_until := 0.0
var _target_until := -10.0
var _stun_start := -10.0
var _stun_hurt := false


func _ready() -> void:
	super()
	_post = global_position
	if role == Role.SERVER:
		_lead = SERVER_LEAD
	if role == Role.LOCAL:
		rotation.y = randf() * TAU


func _physics_process(delta: float) -> void:
	_update_target()
	var hero := _target
	if role == Role.LOCAL:
		_watch(hero)
	var to_hero := Vector3.ZERO
	var hero_distance := INF
	if hero != null:
		to_hero = hero.global_position - global_position
		to_hero.y = 0.0
		hero_distance = to_hero.length()
	var wanted := Vector3.ZERO
	match _state:
		&"guard":
			if hero_distance < AGGRO_RANGE:
				_state = &"taunt"
				_taunt_until = _clock + TAUNT_TIME
				_busy = true
				_play(&"Taunt", 1.0, true)
		&"taunt":
			_turn_toward(to_hero, delta)
		&"chase":
			if hero_distance > LEASH_RANGE or _post_distance() > POST_RANGE:
				_state = &"return"
			else:
				_turn_toward(to_hero, delta)
				var slot := _role(hero)
				if slot != &"circle" and _wants_to_call(hero, slot):
					_begin_windup()
				elif slot != &"circle":
					wanted = _slot_velocity(hero)
				else:
					wanted = _orbit(hero, CIRCLE_RADIUS, ORBIT_SPEED)
		&"windup", &"attack":
			_turn_toward(to_hero, delta)
		&"return":
			var to_post := _post - global_position
			to_post.y = 0.0
			if hero_distance < AGGRO_RANGE * 0.6 and _post_distance() < POST_RANGE:
				_state = &"chase"
			elif to_post.length() < 0.5:
				_state = &"guard"
			else:
				_turn_toward(to_post, delta)
				wanted = to_post.normalized() * WALK_SPEED
	velocity.x = wanted.x
	velocity.z = wanted.z
	velocity.y = velocity.y - GRAVITY * delta if not is_on_floor() else 0.0
	move_and_slide()
	if not _busy:
		var speed := Vector2(velocity.x, velocity.z).length()
		if speed > 0.1:
			_play(&"Walk", clampf(speed / WALK_CLIP_SPEED, 0.6, 3.6))
		else:
			_play(&"Idle")


## Chooses whom to fight (see _choose_target), not more than once per RETARGET_TIME and never in
## the middle of a series.
func _update_target() -> void:
	if _target != null and not is_instance_valid(_target):
		_target = null
	if _state in [&"windup", &"attack", &"stun"] and _target != null:
		return
	if _state != &"chase":
		_target = _nearest_hero()
		_target_until = -10.0
		return
	if _target != null and _clock < _target_until:
		return
	_target_until = _clock + RETARGET_TIME
	_target = _choose_target()


## The Gardien takes most of the aggro: the MAX_FIGHTERS knights closest to him fight him, and
## the others rush the Archer or the Barde (the nearest one). Without a Gardien, or without
## anybody else, everybody fights the nearest hero.
func _choose_target() -> Node3D:
	var tank: Node3D = null
	var others: Array = []
	for node in _heroes():
		var hero := node as Node3D
		if hero == null:
			continue
		if hero.has_method("is_gardien") and hero.is_gardien():
			tank = hero
		else:
			others.append(hero)
	if tank == null or others.is_empty():
		return _nearest_hero()
	var team: Array = []
	for other in _enemies():
		var locked: bool = other.state() in [&"windup", &"attack", &"stun"]
		if (locked and other.target() == tank) or (not locked and other.state() == &"chase"):
			team.append(other)
	team.sort_custom(func(a: Node, b: Node) -> bool: return a._closer_than(b, tank))
	if self in team.slice(0, MAX_FIGHTERS):
		return tank
	var best: Node3D = others[0]
	for hero: Node3D in others:
		if _flat_distance(hero) < _flat_distance(best):
			best = hero
	return best


## Warns on the next free drum (red pulse); the strikes follow from the pattern.
func _begin_windup() -> void:
	_setup_series(_earliest_slot())
	_state = &"windup"
	_busy = true
	_play(&"Idle")


func _update_attack() -> void:
	if _state == &"taunt" and _clock >= _taunt_until:
		_busy = false
		_state = &"chase"
	if _state == &"stun" and _clock >= _stun_until:
		_busy = false
		_state = &"chase"
	if _state == &"attack" and _struck and _clock >= end_time() + _grace() + _attack_tail():
		# The attack ends on the clock, not on the end of an animation (a clip cut short by
		# the next one of a series never ends).
		_busy = false
		_state = &"chase"
	if _state not in [&"windup", &"attack"] or _hits.is_empty():
		return
	# Safety: an attack that lasts far longer than its pattern is dropped.
	if _clock > end_time() + _grace() + 2.0:
		_busy = false
		_struck = true
		_state = &"chase"
		return
	_sound_pulses()
	# Each Attack clip starts so that the sword falls exactly on its strike.
	var hit_at := FAST_HIT_AT if _hits.size() > 1 else ATTACK_HIT_AT
	if _clip_index < _hits.size() and _clock >= _hits[_clip_index] - hit_at:
		_state = &"attack"
		_clip_index += 1
		_play_swing()
	if _hit_index < _clip_index and _clock >= _hits[_hit_index] + _grace():
		var hit_time: float = _hits[_hit_index]
		_blocked = _blocked_hits[_hit_index]
		_hit_index += 1
		var last := _hit_index == _hits.size()
		var all_parried := not _blocked_hits.has(false)
		if _blocked:
			_deflect(last and all_parried)
		else:
			_land_strike(hit_time)
		if last:
			_struck = true
			_next_warn = _hits.back() + REST_BEATS * Conductor.beat_duration()
			if all_parried:
				_stun(hit_time)


## Seconds a strike waits for a parry that is on its way: the lag of the hero it strikes.
func _grace() -> float:
	var hero := target() if target() != null else _nearest_hero()
	var lag: float = hero.lag if hero != null and "lag" in hero else 0.0
	return hit_grace + lag


## The sword has fallen (at `hit_time`, on the drum clock): a hero in reach whose shield is
## not up is hit.
func _land_strike(hit_time: float = INF) -> void:
	var hero := target() if target() != null else _nearest_hero()
	if hero == null or _blocked or not hero.has_method("take_hit"):
		return
	var offset := hero.global_position - global_position
	offset.y = 0.0
	if offset.length() > STRIKE_REACH:
		return
	var shield := _shield_of(hero)
	if shield != null:
		var time := _clock if hit_time == INF else hit_time
		if shield.has_method("guarding_at") and shield.guarding_at(time):
			return
		if not shield.has_method("guarding_at") and shield.has_method("is_guarding"):
			if shield.is_guarding():
				return
	hero.take_hit(global_position)


## An arrow leaves the bow (the Archer, here or on another screen) at `at` (the drum clock,
## now when omitted), from `origin` along `direction`: it is for the knight the shot is aimed
## at, the one closest to that line (none when nobody is within AIM_RADIUS of it). Nothing
## else matters, not where the arrow lands.
func shot_at(origin: Vector3, direction: Vector3, at: float = INF, forgive: float = 0.0) -> void:
	var mine := aim_error(origin, direction)
	if mine == INF:
		return
	for other in _enemies():
		if other == self:
			continue
		var theirs: float = other.aim_error(origin, direction)
		if (
			theirs < mine
			or (is_equal_approx(theirs, mine) and other.get_instance_id() < get_instance_id())
		):
			return
	shot_fired(at, forgive)


## The shot reached this knight: if it is stunned, it loses a life point; one per stun.
func shot_fired(at: float = INF, forgive: float = 0.0) -> void:
	var time := _clock if at == INF else at
	if _state == &"dead" or _stun_hurt:
		return
	if time < _stun_start - forgive or time > _stun_until + SHOT_GRACE + forgive:
		return
	_stun_hurt = true
	set_hp(hp - 1)
	if role != Role.SERVER:
		JudgementPopup.of(get_parent()).show_text("Touché!", HIT_COLOR)
		Audio.play(&"arrow_impact")
	if hp <= 0:
		_die()


## The knight falls: its glow goes out, it stops fighting and leaves the others alone.
func _die() -> void:
	_state = &"dead"
	_busy = true
	remove_from_group(&"enemy")
	_shape.set_deferred("disabled", true)
	_play_death()
	if role == Role.LOCAL:
		get_tree().create_timer(CORPSE_TIME).timeout.connect(queue_free)


## The whole series was parried, the last strike falling at `from_time`: the knight reels for
## STUN_STEPS sixteenths of a beat.
func _stun(from_time: float = INF) -> void:
	var start := _clock if from_time == INF else from_time
	var length := STUN_STEPS * Conductor.beat_duration() / 4.0
	_stun_start = start
	_stun_until = start + length
	_stun_hurt = false
	_state = &"stun"
	_busy = true
	_play(&"Hit", STUN_CLIP_LENGTH / length, true)


## What this knight does around the hero: &"striker" (a fighter whose turn it is: goes in and
## attacks; the one that has waited longest), &"fighter" (one of the MAX_FIGHTERS closest:
## stays close and waits for its turn), or &"circle" (the others, circling around).
func _role(hero: Node3D) -> StringName:
	if self not in _fighters(hero):
		return &"circle"
	return &"striker" if _striker(hero) == self else &"fighter"


## The fighter whose turn it is to strike: the one that has waited longest.
func _striker(hero: Node3D) -> Node:
	var best: Node = null
	for peer: Node in _fighters(hero):
		if (
			not peer.is_attacking()
			and peer.state() != &"stun"
			and (best == null or peer._comes_before(best, hero))
		):
			best = peer
	return best


## True when this knight is in reach of the hero and free to start its pattern.
func _can_call(hero: Node3D) -> bool:
	return _state == &"chase" and _flat_distance(hero) < ATTACK_RANGE and _may_call()


## A knight calls its attack when it can and it is its turn, or when the one whose turn it is
## cannot (out of reach, resting...): nobody may wait forever for a knight that does not strike.
func _wants_to_call(hero: Node3D, role: StringName) -> bool:
	if not _can_call(hero):
		return false
	if role == &"striker":
		return true
	var striker := _striker(hero)
	return striker == null or not striker._can_call(hero)


## The MAX_FIGHTERS knights in fight mode around the hero: the closest ones.
func _fighters(hero: Node3D) -> Array:
	var peers: Array = []
	for other in _enemies():
		if (
			other.state() in [&"chase", &"windup", &"attack", &"stun"]
			and (other.target() == null or other.target() == hero)
		):
			peers.append(other)
	peers.sort_custom(func(a: Node, b: Node) -> bool: return a._closer_than(b, hero))
	return peers.slice(0, MAX_FIGHTERS)


## Velocity toward this fighter's place: the fighters stand evenly spread around the hero, at
## FIGHT_RADIUS, so every attack can be seen coming. The places turn with the fighters.
func _slot_velocity(hero: Node3D) -> Vector3:
	var fighters := _fighters(hero)
	var count := fighters.size()
	if self not in fighters:
		return Vector3.ZERO
	var bearings: Dictionary = {}
	for fighter: Node3D in fighters:
		var from: Vector3 = fighter.global_position - hero.global_position
		bearings[fighter] = atan2(from.x, from.z)
	fighters.sort_custom(func(a: Node, b: Node) -> bool: return bearings[a] < bearings[b])
	var sin_sum := 0.0
	var cos_sum := 0.0
	for i in count:
		var offset: float = bearings[fighters[i]] - i * TAU / count
		sin_sum += sin(offset)
		cos_sum += cos(offset)
	var angle := atan2(sin_sum, cos_sum) + fighters.find(self) * TAU / count
	var target := hero.global_position + Vector3(sin(angle), 0.0, cos(angle)) * FIGHT_RADIUS
	var to_slot := target - global_position
	to_slot.y = 0.0
	var result := to_slot.normalized() * clampf(to_slot.length() * 3.0, 0.0, CHASE_SPEED)
	return (result + _push_apart()).limit_length(CHASE_SPEED)


## Push away from the knights that are too close.
func _push_apart() -> Vector3:
	var result := Vector3.ZERO
	for other in _enemies():
		if other == self:
			continue
		var apart: Vector3 = global_position - other.global_position
		apart.y = 0.0
		if apart.length() < SEPARATION:
			result += apart.normalized() * (SEPARATION - apart.length()) * 3.0
	return result


## Fighting order: the knights that are attacking, then the closest to the hero.
func _closer_than(other: Node, hero: Node3D) -> bool:
	if is_attacking() != other.is_attacking():
		return is_attacking()
	var mine := _flat_distance(hero)
	var theirs: float = other._flat_distance(hero)
	if not is_equal_approx(mine, theirs):
		return mine < theirs
	return get_instance_id() < other.get_instance_id()


## Order of the knights around the hero: the one that struck the longest ago, then the closest.
func _comes_before(other: Node, hero: Node3D) -> bool:
	if not is_equal_approx(_strike_time, other._strike_time):
		return _strike_time < other._strike_time
	var mine := _flat_distance(hero)
	var theirs: float = other._flat_distance(hero)
	if not is_equal_approx(mine, theirs):
		return mine < theirs
	return get_instance_id() < other.get_instance_id()


## Velocity that circles the hero at this radius, keeping clear of the other knights.
func _orbit(hero: Node3D, radius: float, speed: float) -> Vector3:
	var away := global_position - hero.global_position
	away.y = 0.0
	var distance := maxf(away.length(), 0.01)
	var outward := away / distance
	var tangent := Vector3(outward.z, 0.0, -outward.x)
	var error := radius - distance
	var sideways := clampf(1.0 - absf(error) / 4.0, 0.0, 1.0)
	var result := tangent * speed * sideways
	result += outward * clampf(error * 2.0, -CHASE_SPEED, CHASE_SPEED)
	return (result + _push_apart()).limit_length(CHASE_SPEED)


## Steps of the pattern (sixteenths of a beat) where the knight strikes.
func _strike_steps() -> Array:
	var pattern: String = _kind()["pattern"]
	var steps: Array = []
	for i in pattern.length():
		if pattern[i] == "a":
			steps.append(i)
	return steps


## First drum (on the beat grid) from which this knight may start its pattern: not before
## its own rest is over, and so that its strikes do not fall on those of another knight (an
## enemy may pulse while another strikes: only the strikes must not meet). Every pattern
## starts on a drum.
func _earliest_slot() -> float:
	var beat := Conductor.beat_duration()
	var step := beat / 4.0
	var steps := _strike_steps()
	var slot := ceilf(maxf(_clock + _lead, _next_warn) / beat - 0.0001) * beat
	for _try in 32:
		var first: float = slot + steps[0] * step
		var last: float = slot + steps[-1] * step
		var free := true
		for other in _enemies():
			if other == self or other.state() not in [&"windup", &"attack"] or other._struck:
				continue
			if (
				first < other.end_time() + step - 0.001
				and last > other.strike_time() - step + 0.001
			):
				free = false
				break
		if free:
			return slot
		slot += beat
	return slot


## The knight may call its attack: it can pulse on the very next drum.
func _may_call() -> bool:
	var beat := Conductor.beat_duration()
	return _earliest_slot() <= ceilf((_clock + _lead) / beat - 0.0001) * beat + 0.001


func _post_distance() -> float:
	return Vector2(global_position.x - _post.x, global_position.z - _post.z).length()


func _turn_toward(direction: Vector3, delta: float) -> void:
	if direction.length() < 0.01:
		return
	var yaw := atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, TURN_SPEED * delta))


func _on_animation_finished(clip: StringName) -> void:
	if clip == &"Taunt":
		_busy = false
		_state = &"chase"
	elif clip == &"Attack" or clip == FAST_CLIP:
		# A series goes on with the next clip: only its last one ends the attack.
		if _state == &"attack" and _struck:
			_busy = false
			_state = &"chase"
	elif clip == &"Hit" and _state == &"attack":
		_busy = false
		_state = &"chase"


## Distance (m) between the knight (its body, from the feet to the head) and the line of a
## shot, or INF when it is behind the bow, too far, or further than AIM_RADIUS from the line.
func aim_error(origin: Vector3, direction: Vector3) -> float:
	var line := direction.normalized()
	var best := INF
	for height: float in [0.2, 0.7, 1.2, 1.7, 2.2]:
		var to_point := global_position + Vector3.UP * height - origin
		var along := to_point.dot(line)
		if along <= 0.0 or along > AIM_RANGE:
			continue
		best = minf(best, (to_point - line * along).length())
	return best if best <= AIM_RADIUS else INF


## The state of the knight for the clients, to send 20 times a second: [x, z, yaw, state, hp,
## time of the red pulse of its series, id of the player it fights], positions relative to `origin`.
func snapshot(origin: Vector3) -> Array:
	return [
		global_position.x - origin.x,
		global_position.z - origin.z,
		rotation.y,
		STATES.find(_state),
		hp,
		_warn_time,
		_target.peer_id if _target != null and "peer_id" in _target else 0
	]
