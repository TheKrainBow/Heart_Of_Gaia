extends CharacterBody3D
## What the knights share, the sim (knight.gd: runs on the server, or alone in a local game)
## and the puppet (knight_puppet.gd: what a client shows of the server's knights): the kinds,
## the series of red pulses and strikes, the parries judged against them, and everything
## that is seen and heard: the model, the glow, the hearts, the drum and the blips.
##
## A possessed skeleton knight (assets/enemies/), guard of the forest beyond the gate. It
## strikes to the beat of the drum: its glow turns red on a pulse (the warning), its sword
## falls on a later one. A Gardien who parries so that the shield is planted right when the
## sword falls blocks perfectly ("Parfait!"); too early or too late says so ("Trop tôt!",
## "Trop tard!"). It has MAX_HP life points, shown above its head.
## Three kinds, told by the colour of the soul (eyes, heart, light) and by the pattern of
## the strikes, one character per sixteenth of a beat (p = red pulse with its sound,
## a = strike): purple "p___a___", blue "p_p_a_a_", gold "p_ppa_aa".

## Who runs this knight: alone in a local game (the clock of the drum, the local hero), on
## the server (the clock of the server, no model, no sound, the heroes of the room), or as a
## puppet of the server's knight (see knight_puppet.gd).
enum Role { LOCAL, SERVER, PUPPET }

## The states of a knight, in the order the snapshots number them.
const STATES: Array = [
	&"guard", &"taunt", &"chase", &"windup", &"attack", &"stun", &"return", &"dead"
]

const JudgementPopup := preload("res://scripts/ui/judgement_popup.gd")
const SoundBank := preload("res://scripts/audio/sound_bank.gd")

const MAX_HP := 3
const HEART_HEIGHT := 2.95
const HEART_SPACING := 0.3
const HEART_FULL := Color(1.0, 0.15, 0.25)
const HEART_EMPTY := Color(0.18, 0.1, 0.12)
## How long (s) the body stays after the death, before it is removed.
const CORPSE_TIME := 4.0

const MODEL_PATH := "res://assets/enemies/Ennemi_Chevalier_Squelette.glb"
const KINDS := {
	&"purple":
	{
		"pattern": "p___a___",
		"pitch": 1.0,
		"tint": Color(1.0, 1.0, 1.0),
		"light": Color(0.69, 0.31, 1.0)
	},
	&"blue":
	{
		"pattern": "p_p_a_a_",
		"pitch": 1.3,
		"tint": Color(0.29, 1.6, 1.0),
		"light": Color(0.25, 0.55, 1.0)
	},
	&"gold":
	{
		"pattern": "p_ppa_aa",
		"pitch": 1.6,
		"tint": Color(1.45, 2.3, 0.15),
		"light": Color(1.0, 0.75, 0.2)
	},
}
const RED_COLOR := Color(1.0, 0.1, 0.05)
const AURA_HEIGHT := 1.35
const AURA_RANGE := 4.0
const AURA_ENERGY := 0.6
## The aura pulses on each beat of the drum: peak light energy added, glow brightness added
## to the eyes and the heart, attack time and fall time (s).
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
const GLOW_PARTS := {"Lueur_Yeux": "eyes", "Lueur_Coeur": "heart", "Lueur_Lame": "blade"}

## The knight is what drums: a 3D drum on every beat, heard from afar (the drum of the
## Conductor is silent, it only keeps the time).
const DRUM_DB := -5.0
## At most this many knights drum on a beat (the closest ones).
const MAX_DRUMS := 2
## Volume of the blip that sounds with each red pulse.
const BLIP_DB := -3.0
const DRUM_UNIT_SIZE := 7.0
const DRUM_MAX_DISTANCE := 45.0
const BLEND := 0.2

## The sword falls this long (s) after the start of the Attack clip.
const ATTACK_HIT_AT := 0.55
## Series of strikes use the short clip, played faster: the sword falls this long (s) after
## its start.
const FAST_CLIP := &"Attack_Fast"
const FAST_SPEED := 1.5
const FAST_HIT_AT := 0.3 / FAST_SPEED
## A parry whose shield is planted within these times (s) of the strike is perfect:
## at most this early, at most this late.
const PERFECT_EARLY := 0.12
const PERFECT_LATE := 0.06
## Parries are judged from this long before the strike, to this long after it (s).
const JUDGE_BEFORE := 0.7
const JUDGE_AFTER := 0.35
const PERFECT_COLOR := Color(1.0, 0.85, 0.3)
const HIT_COLOR := Color(0.4, 0.95, 0.5)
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
## Life points left.
var hp := MAX_HP
## See Role. Set before the knight is added to the level.
var role: Role = Role.LOCAL
## The server: the node whose children are the heroes of the knight's room.
var heroes_root: Node

var _anim: AnimationPlayer
var _state := &"guard"
var _busy := false
var _light: OmniLight3D
var _glows: Array = []
var _clock := 0.0
var _beat_index := -1000000
## Times of the red pulses of the series, and how many have sounded.
var _pulses: Array = []
var _pulse_index := 0
## Time (s on the drum clock) of the red pulse, and of the first strike of the series.
var _warn_time := -10.0
var _strike_time := -10.0
## Times of the strikes of the series, and how many clips and strikes are done.
var _hits: Array = []
var _clip_index := 0
var _hit_index := 0
var _struck := false
## Per strike of the series: parried (judged) already, and parried perfectly.
var _judged_hits: Array = []
var _blocked_hits: Array = []
var _blocked := false
var _hearts: Array = []
var _shape: CollisionShape3D
var _drum: AudioStreamPlayer3D
var _blip: AudioStreamPlayer3D
var _watched: Node = null
## The hero this knight fights (see knight.gd), or null.
var _target: Node3D


func _ready() -> void:
	add_to_group(&"enemy")
	collision_layer = 2
	# Layer 2 too: the knights collide with each other (and with the villagers).
	collision_mask = 3
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.5
	capsule.height = 2.0
	_shape = CollisionShape3D.new()
	_shape.shape = capsule
	_shape.position.y = 1.0
	add_child(_shape)
	# The server does not need to see or hear anything.
	if role == Role.SERVER:
		return
	_build_hearts()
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
	_drum = _make_speaker(SoundBank.drum_soft(), SoundBank.BUS_AMBIENCE, DRUM_DB)
	_blip = _make_speaker(SoundBank.pulse_blip(), SoundBank.BUS_SFX, BLIP_DB)
	_play(&"Idle")


func _make_speaker(stream: AudioStream, bus: StringName, volume_db: float) -> AudioStreamPlayer3D:
	var speaker := AudioStreamPlayer3D.new()
	speaker.stream = stream
	speaker.bus = bus
	speaker.volume_db = volume_db
	speaker.unit_size = DRUM_UNIT_SIZE
	speaker.max_distance = DRUM_MAX_DISTANCE
	speaker.position.y = AURA_HEIGHT
	add_child(speaker)
	return speaker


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
## before it): &"early", &"late" or &"perfect". `forgive` (s) widens the perfect window on both
## sides: the kindness owed to a player whose connection is slow.
static func verdict(planted: float, forgive: float = 0.0) -> StringName:
	if planted < -PERFECT_EARLY - forgive:
		return &"early"
	if planted > PERFECT_LATE + forgive:
		return &"late"
	return &"perfect"


## A parry of the hero started at `at` (the drum clock; now when omitted): judges it against
## the strike of the series it is closest to (every strike has its own parry). A perfect one
## blocks that strike. `forgive` (s) is the kindness for a slow connection (see _forgive()).
func judge_parry(at: float = INF, forgive: float = -1.0) -> void:
	if _state not in [&"windup", &"attack"] or _hits.is_empty():
		return
	var time := _clock if at == INF else at
	var found := _parry_target(time)
	var target: int = found[0]
	if target < 0:
		return
	# Another knight whose strike is closer to this parry takes it.
	for other in _enemies():
		if other == self or other.state() not in [&"windup", &"attack"]:
			continue
		var theirs: Array = other._parry_target(time)
		if theirs[0] >= 0 and theirs[1] < found[1]:
			return
	_judged_hits[target] = true
	var seen := verdict(time + 0.07 - _hits[target], _forgive() if forgive < 0.0 else forgive)
	if seen == &"perfect":
		_blocked_hits[target] = true
	if role != Role.SERVER:
		var popup := JudgementPopup.of(get_parent())
		match seen:
			&"early":
				popup.show_text("Trop tôt!", MISS_COLOR)
			&"late":
				popup.show_text("Trop tard!", MISS_COLOR)
			_:
				popup.show_text("Parfait!", PERFECT_COLOR)


## How much (s) a parry or a shot is forgiven for the connection of the player: none here.
func _forgive() -> float:
	return 0.0


## The strike of the series this knight would judge a parry started at `time` against:
## [index, distance in seconds between the shield being planted and the strike], or
## [-1, INF] when none.
func _parry_target(time: float) -> Array:
	var target := -1
	var closest := INF
	for i in _hits.size():
		var planted: float = time + 0.07 - _hits[i]
		if _judged_hits[i] or planted < -JUDGE_BEFORE or planted > JUDGE_AFTER:
			continue
		if absf(planted) < closest:
			target = i
			closest = absf(planted)
	return [target, closest]


## Prepares the series that starts with a red pulse at `warn_time` (on a drum): the times of
## its pulses and strikes, from the pattern of the kind.
func _setup_series(warn_time: float) -> void:
	var beat := Conductor.beat_duration()
	_warn_time = warn_time
	_hits.clear()
	_pulses.clear()
	var pattern: String = _kind()["pattern"]
	for i in pattern.length():
		if pattern[i] == "a":
			_hits.append(warn_time + i * beat / 4.0)
		elif pattern[i] == "p":
			_pulses.append(warn_time + i * beat / 4.0)
	_strike_time = _hits[0]
	_pulse_index = 0
	_clip_index = 0
	_hit_index = 0
	_blocked = false
	_struck = false
	_judged_hits.clear()
	_blocked_hits.clear()
	for _hit in _hits:
		_judged_hits.append(false)
		_blocked_hits.append(false)


## The drum clock: the drum of the Conductor in a local game, the time of the server (the same
## for everyone) otherwise.
func _read_clock(delta: float) -> void:
	if role == Role.LOCAL:
		if Conductor.is_running():
			_clock = Conductor.beat_position() * Conductor.beat_duration()
		else:
			_clock += delta
	else:
		_clock = Net.server_time()


func _process(delta: float) -> void:
	_read_clock(delta)
	var index := floori(_clock / Conductor.beat_duration())
	if index != _beat_index:
		_beat_index = index
		if role != Role.SERVER:
			_on_beat(index)
	_update_attack()
	if role != Role.SERVER:
		_apply_glow()


## What the knight does with the series on its clock (the sim and the puppet each have theirs).
func _update_attack() -> void:
	pass


## The sound of the red pulses that are due.
func _sound_pulses() -> void:
	if _pulse_index < _pulses.size() and _clock >= _pulses[_pulse_index]:
		_pulse_index += 1
		if _blip != null:
			_blip.pitch_scale = _kind()["pitch"]
			_blip.play()


## Starts the swing that makes the strike number `index` fall on time.
func _play_swing() -> void:
	var fast: bool = _hits.size() > 1
	_play(FAST_CLIP if fast else &"Attack", FAST_SPEED if fast else 1.0, true)


## Time (s) the swing of the last strike keeps going after it falls.
func _attack_tail() -> float:
	if _hits.size() > 1:
		return 0.6 / FAST_SPEED - FAST_HIT_AT
	return 1.1 - ATTACK_HIT_AT


## The knights of the same level (the siblings), without the fallen ones.
func _enemies() -> Array:
	var result: Array = []
	for child in get_parent().get_children():
		if child.has_method("_parry_target") and child.state() != &"dead":
			result.append(child)
	return result


## The heroes this knight fights: those of its room on the server, the local one otherwise.
func _heroes() -> Array:
	if heroes_root != null:
		return heroes_root.get_children()
	return get_tree().get_nodes_in_group(&"player")


func _flat_distance(hero: Node3D) -> float:
	return (
		Vector2(
			global_position.x - hero.global_position.x, global_position.z - hero.global_position.z
		)
		. length()
	)


func _nearest_hero() -> Node3D:
	var best: Node3D = null
	var best_distance := INF
	for node in _heroes():
		var hero := node as Node3D
		if hero == null:
			continue
		var distance := hero.global_position.distance_to(global_position)
		if distance < best_distance:
			best = hero
			best_distance = distance
	return best


func _on_animation_finished(_clip: StringName) -> void:
	pass


## The visual of the Gardien's shield, or null (the Archer and the Barde have none).
func _shield_of(hero: Node3D) -> Node:
	return hero.hero() if hero != null and hero.has_method("hero") else null


## The hero this knight fights, or null (also when that hero has left).
func target() -> Node3D:
	if _target == null or not is_instance_valid(_target) or not _heroes().has(_target):
		return null
	return _target


## The local Gardien parries: it concerns this knight only if it is the one it fights.
func _on_parry_started() -> void:
	if _is_my_target():
		judge_parry()


## True when the hero of this screen is the one this knight fights.
func _is_my_target() -> bool:
	return true


## Listens to the parries of the hero (only the Gardien has any).
func _watch(hero: Node3D) -> void:
	if hero == null or hero == _watched:
		return
	_watched = hero
	var visual: Node = hero.hero() if hero.has_method("hero") else null
	if (
		visual != null
		and visual.has_signal("parry_started")
		and not visual.is_connected("parry_started", _on_parry_started)
	):
		visual.connect("parry_started", _on_parry_started)


## Sets the life points (a hit, or what the server says) and the hearts.
func set_hp(value: int) -> void:
	hp = value
	_refresh_hearts()


## The fall: the hearts go, the knight lies down; the glow goes out in _apply_glow.
func _play_death() -> void:
	for heart: Node in _hearts:
		heart.visible = false
	_play(&"Death", 1.0, true)


func _on_beat(_index: int) -> void:
	if _state == &"dead":
		return
	# Only the closest knights drum: a crowd does not saturate the sound.
	var hero := _nearest_hero()
	if hero != null:
		var closer := 0
		for other in _enemies():
			if other != self and other._flat_distance(hero) < _flat_distance(hero):
				closer += 1
		if closer >= MAX_DRUMS:
			return
	_drum.play()


## A strike parried perfectly falls: the sword rebounds on the shield, with a flash of light.
## The last strike of a series all parried rings with its own sound.
func _deflect(last: bool) -> void:
	if role == Role.SERVER:
		return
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
	# The shield is free at once: the Gardien can parry again, whatever the pace of the series.
	var visual := _shield_of(_nearest_hero())
	if visual != null and visual.has_method("reset_parry"):
		visual.reset_parry()


func _play(clip: StringName, speed := 1.0, restart := false) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	# The speed lives in speed_scale only: a stale one (the run) must never reach a swing.
	_anim.speed_scale = speed
	if _anim.current_animation == clip and _anim.is_playing() and not restart:
		return
	_anim.play(clip, BLEND)
	# Playing the clip that already plays does not restart it: go back to its start.
	if restart:
		_anim.seek(0.0, true)


## Three hearts above the head: full while the life point is there.
func _build_hearts() -> void:
	for i in MAX_HP:
		var heart := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.1
		sphere.height = 0.2
		heart.mesh = sphere
		heart.material_override = StandardMaterial3D.new()
		heart.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		heart.material_override.render_priority = 10
		heart.position = Vector3((i - (MAX_HP - 1) * 0.5) * HEART_SPACING, HEART_HEIGHT, 0.0)
		heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(heart)
		_hearts.append(heart)
	_refresh_hearts()


func _refresh_hearts() -> void:
	for i in _hearts.size():
		var material := (_hearts[i] as MeshInstance3D).material_override as StandardMaterial3D
		material.albedo_color = HEART_FULL if i < hp else HEART_EMPTY


func _beat_phase() -> float:
	return fposmod(_clock, Conductor.beat_duration())


## Glow of the eyes and the heart: a soft violet pulse on every drum, and the red
## pulse of the warning; the eyes and the blade stay red until the attack is done.
func _apply_glow() -> void:
	if _light == null:
		return
	if _state == &"dead":
		_light.light_energy = 0.0
		for entry: Array in _glows:
			entry[1].albedo_color = Color.BLACK
		return
	var soul := _pulse(_beat_phase())
	var warning := 0.0
	for pulse_time: float in _pulses:
		warning = maxf(warning, _red_pulse(_clock - pulse_time))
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
