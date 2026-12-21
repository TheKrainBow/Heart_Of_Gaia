extends CharacterBody3D
## A possessed skeleton knight (assets/enemies/), guard of the forest beyond the gate.
## It stands at its post, taunts a hero who comes close, runs up to it and attacks to
## the beat of the background drum: its glow turns red on one drum (the warning), its
## sword falls on the next one. A Gardien who parries so that the shield is planted
## right when the sword falls blocks perfectly ("Parfait!"); too early or too late says
## so ("Trop tôt!", "Trop tard!"). It deals no damage yet (no health exists for the
## heroes). Local to each client: the server does not relay the enemies.
## Three kinds, told by the colour of the soul (eyes, heart, light) and by the pattern of
## the strikes after the red pulse, one character per sixteenth of a beat (a = strike):
## purple "a___", blue "a_a_", gold "a_aa". A perfect block of the first strike cancels the
## rest of the series; otherwise each strike hits unless the shield happens to be up.

const JudgementPopup := preload("res://scripts/ui/judgement_popup.gd")
const SoundBank := preload("res://scripts/audio/sound_bank.gd")

const MODEL_PATH := "res://assets/enemies/Ennemi_Chevalier_Squelette.glb"
const KINDS := {
	&"purple": {"pattern": "a___", "tint": Color(1.0, 1.0, 1.0), "light": Color(0.69, 0.31, 1.0)},
	&"blue": {"pattern": "a_a_", "tint": Color(0.29, 1.6, 1.0), "light": Color(0.25, 0.55, 1.0)},
	&"gold": {"pattern": "a_aa", "tint": Color(1.45, 2.3, 0.15), "light": Color(1.0, 0.75, 0.2)},
}
const RED_COLOR := Color(1.0, 0.1, 0.05)
const AURA_HEIGHT := 1.35
const AURA_RANGE := 4.0
const AURA_ENERGY := 0.6
## The aura pulses on each beat of the background drum: peak light energy added, glow
## brightness added to the eyes and the heart, attack time and fall time (s).
const PULSE_ENERGY := 2.6
const PULSE_GLOW := 0.8
const PULSE_ATTACK := 0.04
const PULSE_FALL := 0.14
## The red pulse (the warning of an attack): rise, plateau and fall (s), light energy.
const RED_ATTACK := 0.03
const RED_PLATEAU := 0.09
const RED_FALL := 0.12
const RED_ENERGY := 5.0
## Brightness of the glow at rest (the same as in the import script), and of the blade.
const GLOW_BASE := 2.6
const BLADE_REST := 0.25
## Glow multipliers (the vertex colours are violet) that give a bright red.
const RED_GLOW := Color(4.6, 0.25, 0.0)
const PULSING_GLOWS: PackedStringArray = ["Lueur_Yeux", "Lueur_Coeur"]
const GLOW_PARTS := {"Lueur_Yeux": "eyes", "Lueur_Coeur": "heart", "Lueur_Lame": "blade"}

## The knight is what drums: a 3D drum on every beat, heard from afar (the drum of the
## Conductor is silent, it only keeps the time).
const DRUM_DB := -5.0
## At most this many knights drum on a beat (the closest ones).
const MAX_DRUMS := 2
const DRUM_UNIT_SIZE := 7.0
const DRUM_MAX_DISTANCE := 45.0

## A hero closer than this (m) wakes the knight.
const AGGRO_RANGE := 13.0
## Past this distance (m) from the hero, or from its post, the knight gives up.
const LEASH_RANGE := 28.0
const POST_RANGE := 34.0
const WALK_SPEED := 1.4
const CHASE_SPEED := 5.0
## Ground speed (m/s) the Walk clip looks right at; the clip is scaled to the speed.
const WALK_CLIP_SPEED := 1.4
const ATTACK_RANGE := 2.2
## The knight runs up to this distance (m) from the hero: close enough to strike, not inside it.
const STOP_DISTANCE := 1.5
const TURN_SPEED := 7.0
const GRAVITY := 25.0
const BLEND := 0.2

## Surrounding: the MAX_FIGHTERS closest knights stay in fight mode, close to the hero
## (FIGHT_RADIUS), and take turns to strike it; the others circle around it at CIRCLE_RADIUS.
const MAX_FIGHTERS := 4
const FIGHT_RADIUS := 1.9
const CIRCLE_RADIUS := 6.0
const ORBIT_SPEED := 1.7
## Knights closer than this (m) to each other push one another apart.
const SEPARATION := 1.7

## The sword falls this long (s) after the start of the Attack clip.
const ATTACK_HIT_AT := 0.55
## Series of strikes use the short clip, played faster: the sword falls this long (s) after
## its start.
const FAST_CLIP := &"Attack_Fast"
const FAST_SPEED := 1.5
const FAST_HIT_AT := 0.3 / FAST_SPEED
## Beats between a strike and the next red pulse: a full silent drum in between.
const REST_BEATS := 2.0
## A parry whose shield is planted within these times (s) of the strike is perfect:
## at most this early, at most this late.
const PERFECT_EARLY := 0.12
const PERFECT_LATE := 0.06
## Parries are judged from this long before the strike, to this long after it (s).
const JUDGE_BEFORE := 0.7
const JUDGE_AFTER := 0.35
## The hero must be this close (m) for the strike to count.
const STRIKE_REACH := 4.0
const PERFECT_COLOR := Color(1.0, 0.85, 0.3)
const MISS_COLOR := Color(1.0, 0.5, 0.3)
## Light of the clash on a perfect block: peak energy and duration (s).
const CLASH_ENERGY := 8.0
const CLASH_TIME := 0.35
## A knight whose whole series was parried perfectly is stunned for this many sixteenths of
## a beat ("ass_": the parried strike, then two sixteenths of stun).
const STUN_STEPS := 2.0
const STUN_CLIP_LENGTH := 0.6

## Kind of knight (a key of KINDS): set before it is added to the level.
var variety: StringName = &"purple"

var _anim: AnimationPlayer
var _post := Vector3.ZERO
var _state := &"guard"
var _busy := false
var _light: OmniLight3D
var _glows: Array = []
var _clock := 0.0
## Time (s on the drum clock) of the red pulse, of the strike, and when the next warning may come.
var _warn_time := -10.0
var _strike_time := -10.0
var _next_warn := 0.0
var _clip_started := false
## Times of the strikes of the series being prepared, and how many clips and strikes are done.
var _hits: Array = []
var _clip_index := 0
var _hit_index := 0
var _struck := false
var _judged := false
var _blocked := false
var _stun_until := -10.0
var _watched: Node = null
var _drum: AudioStreamPlayer3D


func _ready() -> void:
	add_to_group(&"enemy")
	collision_layer = 2
	collision_mask = 1
	_post = global_position
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 2.0
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 1.0
	add_child(shape)
	var packed := load(MODEL_PATH) as PackedScene
	if packed != null:
		var model := packed.instantiate() as Node3D
		model.name = "Model"
		# The model faces +Z; the body faces -Z like every character.
		model.rotation.y = PI
		add_child(model)
		_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_collect_glows(model)
	if _anim != null:
		_anim.animation_finished.connect(_on_animation_finished)
	_light = OmniLight3D.new()
	_light.light_color = _kind()["light"]
	_light.omni_range = AURA_RANGE
	_light.light_energy = AURA_ENERGY
	_light.position.y = AURA_HEIGHT
	add_child(_light)
	_drum = AudioStreamPlayer3D.new()
	_drum.stream = SoundBank.drum_soft()
	_drum.bus = SoundBank.BUS_AMBIENCE
	_drum.volume_db = DRUM_DB
	_drum.unit_size = DRUM_UNIT_SIZE
	_drum.max_distance = DRUM_MAX_DISTANCE
	_drum.position.y = AURA_HEIGHT
	add_child(_drum)
	Conductor.beat.connect(_on_beat)
	rotation.y = randf() * TAU
	_play(&"Idle")


## True from the start of the warning until the sword has fallen.
func is_attacking() -> bool:
	return _state in [&"windup", &"attack"] and not _struck


func state() -> StringName:
	return _state


## Seconds on the drum clock: beats fall on multiples of Conductor.beat_duration().
func now() -> float:
	return _clock


## Time of the first strike being prepared (the drum after the red pulse), or -10 when none.
func strike_time() -> float:
	return _strike_time


## Time of the last strike of the series, or -10 when none.
func end_time() -> float:
	return -10.0 if _hits.is_empty() else _hits.back()


func _kind() -> Dictionary:
	return KINDS.get(variety, KINDS[&"purple"])


## Verdict on a parry whose shield is planted `planted` seconds after the strike (negative:
## before it): &"early", &"late" or &"perfect".
static func verdict(planted: float) -> StringName:
	if planted < -PERFECT_EARLY:
		return &"early"
	if planted > PERFECT_LATE:
		return &"late"
	return &"perfect"


## A parry of the hero started now: judges it against the coming (or just fallen) strike.
func judge_parry() -> void:
	if _judged or _state not in [&"windup", &"attack"]:
		return
	var planted := _clock + 0.07 - _strike_time
	if planted < -JUDGE_BEFORE or planted > JUDGE_AFTER:
		return
	_judged = true
	var popup := JudgementPopup.of(get_parent())
	match verdict(planted):
		&"early":
			popup.show_text("Trop tôt!", MISS_COLOR)
		&"late":
			popup.show_text("Trop tard!", MISS_COLOR)
		_:
			popup.show_text("Parfait!", PERFECT_COLOR)
			_blocked = true


func _process(delta: float) -> void:
	if Conductor.is_running():
		_clock = Conductor.beat_position() * Conductor.beat_duration()
	else:
		_clock += delta
	_update_attack()
	_apply_glow()


func _physics_process(delta: float) -> void:
	var hero := _nearest_hero()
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
				_busy = true
				_play(&"Taunt", 1.0, true)
		&"taunt":
			_turn_toward(to_hero, delta)
		&"chase":
			if hero_distance > LEASH_RANGE or _post_distance() > POST_RANGE:
				_state = &"return"
			else:
				_turn_toward(to_hero, delta)
				var role := _role(hero)
				if role == &"striker":
					if hero_distance < ATTACK_RANGE and _clock >= _next_warn and not _others_busy():
						_begin_windup()
					elif hero_distance > STOP_DISTANCE:
						wanted = to_hero.normalized() * CHASE_SPEED
				elif role == &"fighter":
					wanted = _orbit(hero, FIGHT_RADIUS, 0.0)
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


## Warns on the next drum (red pulse); the sword falls on the one after.
func _begin_windup() -> void:
	var beat := Conductor.beat_duration()
	_warn_time = maxf(ceilf(_clock / beat) * beat, maxf(_next_warn, _others_free_at()))
	_strike_time = _warn_time + beat
	_hits.clear()
	var pattern: String = _kind()["pattern"]
	for i in pattern.length():
		if pattern[i] == "a":
			_hits.append(_strike_time + i * beat / 4.0)
	_clip_index = 0
	_hit_index = 0
	_state = &"windup"
	_busy = true
	_clip_started = false
	_blocked = false
	_struck = false
	_judged = false
	_play(&"Idle")


func _update_attack() -> void:
	if _state == &"stun" and _clock >= _stun_until:
		_busy = false
		_state = &"chase"
	if _state not in [&"windup", &"attack"] or _hits.is_empty():
		return
	# Each Attack clip starts so that the sword falls exactly on its strike.
	var fast: bool = _kind()["pattern"] != "a___"
	var hit_at := FAST_HIT_AT if fast else ATTACK_HIT_AT
	if _clip_index < _hits.size() and _clock >= _hits[_clip_index] - hit_at:
		_clip_started = true
		_state = &"attack"
		_clip_index += 1
		_play(FAST_CLIP if fast else &"Attack", FAST_SPEED if fast else 1.0, true)
	if _hit_index < _clip_index and _clock >= _hits[_hit_index]:
		_hit_index += 1
		var last := _hit_index == _hits.size()
		if _blocked:
			_deflect(last)
		else:
			_land_strike()
		if last:
			_struck = true
			_next_warn = _hits.back() + REST_BEATS * Conductor.beat_duration()
			if _blocked:
				_stun()


## What this knight does around the hero: &"striker" (a fighter whose turn it is: goes in and
## attacks; the one that has waited longest), &"fighter" (one of the MAX_FIGHTERS closest:
## stays close and waits for its turn), or &"circle" (the others, circling around).
func _role(hero: Node3D) -> StringName:
	var peers: Array = []
	for other in get_tree().get_nodes_in_group(&"enemy"):
		if other.state() in [&"chase", &"windup", &"attack", &"stun"]:
			peers.append(other)
	peers.sort_custom(func(a: Node, b: Node) -> bool: return a._closer_than(b, hero))
	var fighters := peers.slice(0, MAX_FIGHTERS)
	if self not in fighters:
		return &"circle"
	var best: Node = null
	for peer: Node in fighters:
		if (
			not peer.is_attacking()
			and peer.state() != &"stun"
			and (best == null or peer._comes_before(best, hero))
		):
			best = peer
	return &"striker" if best == self else &"fighter"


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


func _flat_distance(hero: Node3D) -> float:
	return (
		Vector2(
			global_position.x - hero.global_position.x, global_position.z - hero.global_position.z
		)
		. length()
	)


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
	for other in get_tree().get_nodes_in_group(&"enemy"):
		if other == self:
			continue
		var apart: Vector3 = global_position - other.global_position
		apart.y = 0.0
		if apart.length() < SEPARATION:
			result += apart.normalized() * (SEPARATION - apart.length()) * 3.0
	return result.limit_length(CHASE_SPEED)


## True while another knight is preparing or swinging a strike that has not fallen yet:
## two knights never attack at the same time.
func _others_busy() -> bool:
	for other in get_tree().get_nodes_in_group(&"enemy"):
		if other != self and other.is_attacking():
			return true
	return false


## Earliest time of the warning of this knight: one drum after the last strike of another
## one, so that the knights take turns, one drum after the other.
func _others_free_at() -> float:
	var free_at := 0.0
	for other in get_tree().get_nodes_in_group(&"enemy"):
		if other != self:
			free_at = maxf(free_at, other.end_time() + Conductor.beat_duration())
	return free_at


func _nearest_hero() -> Node3D:
	var best: Node3D = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group(&"player"):
		var hero := node as Node3D
		if hero == null:
			continue
		var distance := hero.global_position.distance_to(global_position)
		if distance < best_distance:
			best = hero
			best_distance = distance
	return best


## Listens to the parries of the hero (only the Gardien has any).
func _watch(hero: Node3D) -> void:
	if hero == null or hero == _watched:
		return
	_watched = hero
	var visual: Node = hero.hero() if hero.has_method("hero") else null
	if (
		visual != null
		and visual.has_signal("parry_started")
		and not visual.is_connected("parry_started", judge_parry)
	):
		visual.connect("parry_started", judge_parry)


func _post_distance() -> float:
	return Vector2(global_position.x - _post.x, global_position.z - _post.z).length()


func _turn_toward(direction: Vector3, delta: float) -> void:
	if direction.length() < 0.01:
		return
	var yaw := atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, TURN_SPEED * delta))


func _play(clip: StringName, speed := 1.0, restart := false) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	# The speed lives in speed_scale only: a stale one (the run) must never reach a swing.
	_anim.speed_scale = speed
	if _anim.current_animation == clip and _anim.is_playing() and not restart:
		return
	_anim.play(clip, BLEND)


func _on_beat(_index: int) -> void:
	# Only the closest knights drum: a crowd does not saturate the sound.
	var hero := _nearest_hero()
	if hero != null:
		var closer := 0
		for other in get_tree().get_nodes_in_group(&"enemy"):
			if other != self and other._flat_distance(hero) < _flat_distance(hero):
				closer += 1
		if closer >= MAX_DRUMS:
			return
	_drum.play()


func _on_animation_finished(clip: StringName) -> void:
	if clip == &"Taunt":
		_busy = false
		_state = &"chase"
	elif clip == &"Attack" or clip == FAST_CLIP:
		if _state == &"attack":
			_busy = false
			_state = &"chase"
	elif clip == &"Hit" and _state == &"attack":
		_busy = false
		_state = &"chase"


## The sword has fallen: a hero in reach whose shield is not up is hit.
func _land_strike() -> void:
	var hero := _nearest_hero()
	if hero == null or _blocked or not hero.has_method("take_hit"):
		return
	var offset := hero.global_position - global_position
	offset.y = 0.0
	if offset.length() > STRIKE_REACH:
		return
	var visual: Node = hero.hero() if hero.has_method("hero") else null
	if visual != null and visual.has_method("is_guarding") and visual.is_guarding():
		return
	hero.take_hit(global_position)


## A strike of a perfectly parried series falls: the sword rebounds on the shield, with a flash
## of light. The last one rings with its own sound.
func _deflect(last: bool) -> void:
	var flash := OmniLight3D.new()
	flash.light_color = PERFECT_COLOR
	flash.omni_range = 7.0
	flash.light_energy = CLASH_ENERGY if last else CLASH_ENERGY * 0.4
	flash.position = Vector3(0.0, 1.4, -1.0)
	add_child(flash)
	var tween := create_tween()
	tween.tween_property(flash, "light_energy", 0.0, CLASH_TIME)
	tween.tween_callback(flash.queue_free)
	Audio.play(&"parry_final" if last else &"block")


## The whole series was parried: the knight reels for STUN_STEPS sixteenths of a beat.
func _stun() -> void:
	var length := STUN_STEPS * Conductor.beat_duration() / 4.0
	_stun_until = _clock + length
	_state = &"stun"
	_busy = true
	_play(&"Hit", STUN_CLIP_LENGTH / length, true)


func _beat_phase() -> float:
	return fposmod(_clock, Conductor.beat_duration())


## Glow of the eyes and the heart: a soft violet pulse on every drum, and the red
## pulse of the warning; the eyes and the blade stay red until the attack is done.
func _apply_glow() -> void:
	var soul := 0.0
	if Conductor.is_running():
		soul = _pulse(_beat_phase())
	var warning := _red_pulse(_clock - _warn_time)
	# From the warning to the end of the attack, the eyes and the blade stay red.
	var hold := 0.0
	if _state in [&"windup", &"attack"] and _clock >= _warn_time:
		hold = 1.0
	_light.light_energy = AURA_ENERGY + PULSE_ENERGY * soul + RED_ENERGY * maxf(warning, hold * 0.4)
	_light.light_color = _kind()["light"].lerp(RED_COLOR, maxf(warning, hold * 0.6))
	for entry: Array in _glows:
		var part: String = entry[0]
		var material: BaseMaterial3D = entry[1]
		var red := warning
		if part != "heart":
			red = maxf(red, hold)
		var base := GLOW_BASE * (1.0 + PULSE_GLOW * soul)
		if part == "blade":
			base = GLOW_BASE * BLADE_REST
		var tint: Color = _kind()["tint"]
		var violet := Color(base * tint.r, base * tint.g, base * tint.b)
		material.albedo_color = violet.lerp(RED_GLOW, red)


## Envelope of a violet pulse, seconds after the beat: quick rise, then a fall.
func _pulse(seconds: float) -> float:
	if seconds < PULSE_ATTACK:
		return seconds / PULSE_ATTACK
	return exp(-(seconds - PULSE_ATTACK) / PULSE_FALL)


## Envelope of the red pulse, seconds after its beat: rise, plateau, fall; 0 before it.
func _red_pulse(seconds: float) -> float:
	if seconds < 0.0:
		return 0.0
	if seconds < RED_ATTACK:
		return seconds / RED_ATTACK
	if seconds < RED_ATTACK + RED_PLATEAU:
		return 1.0
	return exp(-(seconds - RED_ATTACK - RED_PLATEAU) / RED_FALL)


## Gives this knight its own copy of the glow materials (the imported ones are shared
## by every knight): the eyes, the heart and the blade.
func _collect_glows(model: Node) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.get_active_material(surface) as BaseMaterial3D
			if source == null or not GLOW_PARTS.has(source.resource_name):
				continue
			var own := source.duplicate() as BaseMaterial3D
			mesh_instance.set_surface_override_material(surface, own)
			_glows.append([GLOW_PARTS[source.resource_name], own])
