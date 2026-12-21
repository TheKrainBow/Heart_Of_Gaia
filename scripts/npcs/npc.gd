extends CharacterBody3D
## A villager. The special ones (kind "special") stay at their post, look at the hero
## and can be talked to; the others walk around the village, stop at its places,
## talk to each other (VillageLife pairs them), look at the hero when it comes
## close and wave to it, children at random.
## The model is a skinned GLB with the clips Idle, Walk, Talk, Action and Hit; the
## clip Wave (raised arm, waving forearm) is built here on the same skeleton.

const Catalog := preload("res://scripts/npcs/npc_catalog.gd")

const WALK_SPEED := 1.25
const CHILD_SPEED := 1.7
## Ground speed (m/s) the Walk clip looks right at; the clip is scaled to the speed.
const WALK_CLIP_SPEED := 1.4
const TURN_SPEED := 8.0
## The villager turns to the hero within this distance (m).
const LOOK_RANGE := 6.0
## Children wave at the hero within this distance (m), and at nobody otherwise.
const WAVE_RANGE := 14.0
const BLEND := 0.25
## A chat that cannot start (the partner never arrives) is dropped after this long.
const CHAT_GIVE_UP := 20.0
## Wave: arm raise (radians) and the sway of the forearm.
const WAVE_RAISE := 2.45
const WAVE_SWAY := 0.5
const WAVE_LENGTH := 2.4

@export var npc_id: String = "villageois"

## Set by VillageLife once the navigation mesh of the village is baked.
var nav_ready := false
var info: Dictionary
var kind := "adult"

var _anim: AnimationPlayer
var _skeleton: Skeleton3D
var _agent: NavigationAgent3D
var _hero: Node3D
var _state := &"idle"
var _timer := 1.0
var _wave_timer := 8.0
var _one_shot := false
var _partner: Node3D
var _chat_spot := Vector3.ZERO
var _chat_kind := &"talk"
var _chat_length := 6.0
var _arrived := false
var _waiting := 0.0
var _stuck_time := 0.0
var _last_position := Vector3.ZERO


func _ready() -> void:
	info = Catalog.info(npc_id)
	kind = info["kind"]
	add_to_group(&"npc")
	if kind == "special":
		add_to_group(&"npc_special")
	if kind == "special":
		# Lives inside a (rotated, scaled) building: keep its own orientation.
		var placed := global_transform
		top_level = true
		global_transform = Transform3D(Basis.IDENTITY, placed.origin)
	collision_layer = 2
	collision_mask = 1
	var height := 1.2 if kind == "child" else 1.8
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = height
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = height * 0.5
	add_child(shape)

	var packed := load(Catalog.model_path(npc_id)) as PackedScene
	if packed != null:
		var model := packed.instantiate() as Node3D
		model.name = "Model"
		# The models face +Z; the body faces -Z like every character.
		model.rotation.y = PI
		if kind != "special":
			model.scale = Vector3.ONE * randf_range(0.96, 1.05)
		add_child(model)
		_anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if _anim != null:
		_anim.animation_finished.connect(_on_animation_finished)
		_build_wave()
	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 0.5
	_agent.target_desired_distance = 0.6
	_agent.radius = 0.4
	_agent.path_max_distance = 3.0
	add_child(_agent)
	_wave_timer = randf_range(4.0, 14.0)
	_timer = randf_range(0.5, 3.0)
	_last_position = global_position
	_play(&"Idle")


## Name shown in the dialogs and prompts.
func display_name() -> String:
	return info.get("label", "Villageois")


func is_special() -> bool:
	return kind == "special"


func state() -> StringName:
	return _state


## Free to be taken for a chat: walking around or standing, not busy.
func is_free() -> bool:
	return kind != "special" and nav_ready and _state in [&"idle", &"walk"] and not _one_shot


## Asks the villager to go to spot, face the partner there and chat for length seconds.
## kind_of_chat: &"talk", or &"play" (children: they play instead).
func start_chat(
	partner: Node3D, spot: Vector3, length: float, kind_of_chat: StringName = &"talk"
) -> void:
	_partner = partner
	_chat_spot = spot
	_chat_length = length
	_chat_kind = kind_of_chat
	_arrived = false
	_waiting = 0.0
	_state = &"go_chat"
	_agent.target_position = spot
	_stuck_time = 0.0


## True while this villager is part of a chat.
func is_chatting() -> bool:
	return _state in [&"go_chat", &"chat"]


func _physics_process(delta: float) -> void:
	if _hero == null or not is_instance_valid(_hero):
		_hero = get_tree().get_first_node_in_group(&"player") as Node3D
	var gravity := 20.0
	velocity.y = 0.0 if is_on_floor() else velocity.y - gravity * delta
	_wave_timer -= delta
	match _state:
		&"idle":
			_process_idle(delta)
		&"walk":
			_process_walk(delta)
		&"go_chat":
			_process_go_chat(delta)
		&"chat":
			_process_chat(delta)
	if _state not in [&"walk", &"go_chat"]:
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
		move_and_slide()


func _process_idle(delta: float) -> void:
	var near := _hero_distance()
	# Faces the hero even in the middle of an action, specials from further away.
	if near < (LOOK_RANGE * 1.6 if kind == "special" else LOOK_RANGE):
		_face_toward(_hero.global_position, delta)
	if _one_shot:
		return
	_timer -= delta
	if kind == "child" and _wave_timer <= 0.0:
		_wave_timer = randf_range(7.0, 18.0)
		_greet(near < WAVE_RANGE)
		return
	if kind == "adult" and near < 8.0 and _wave_timer <= 0.0:
		_wave_timer = randf_range(30.0, 60.0)
		if info.get("greet", "") != "":
			_greet(true)
			return
	if _timer <= 0.0:
		_decide()


## Waves (children's "coucou"); facing the hero when it is around.
func _greet(toward_hero: bool) -> void:
	if toward_hero and _hero != null:
		var flat := _hero.global_position - global_position
		rotation.y = atan2(-flat.x, -flat.z)
	var clip: String = info.get("greet", "Wave")
	_play_once(StringName(clip))


func _decide() -> void:
	_timer = randf_range(2.0, 6.0)
	var roll := randf()
	if kind == "special":
		if roll < 0.55:
			_play_once(&"Action")
			_timer = randf_range(6.0, 12.0)
		return
	if not nav_ready:
		return
	if roll < 0.62:
		_wander()
	elif roll < 0.82:
		_play_once(&"Action")


func _wander() -> void:
	var life := get_tree().get_first_node_in_group(&"village_life")
	if life == null:
		return
	var target: Vector3 = life.random_destination(global_position)
	_agent.target_position = target
	_state = &"walk"
	_stuck_time = 0.0
	_last_position = global_position


func _process_walk(delta: float) -> void:
	if _step_along_path(delta):
		_state = &"idle"
		_timer = randf_range(2.0, 7.0)
		_play(&"Idle")
		# At a place of the village: do the villager's own gesture sometimes.
		if randf() < 0.4:
			_play_once(&"Action")


func _process_go_chat(delta: float) -> void:
	if _partner == null or not is_instance_valid(_partner) or not _partner.is_chatting():
		_end_chat()
		return
	_waiting += delta
	if not _arrived and _step_along_path(delta):
		_arrived = true
		_play(&"Idle")
	if _arrived:
		_face_toward(_partner.global_position, delta)
		if _partner.get("_arrived") == true:
			_state = &"chat"
			_timer = _chat_length
			_play(&"Talk" if _chat_kind == &"talk" else &"Action")
	elif _waiting > CHAT_GIVE_UP:
		_end_chat()


func _process_chat(delta: float) -> void:
	if _partner == null or not is_instance_valid(_partner):
		_end_chat()
		return
	_face_toward(_partner.global_position, delta)
	_timer -= delta
	if _chat_kind == &"play" and not _one_shot and randf() < delta * 0.5:
		_play_once(&"Action")
	if _timer <= 0.0:
		_end_chat()


func _end_chat() -> void:
	_partner = null
	_state = &"idle"
	_timer = randf_range(1.0, 4.0)
	_one_shot = false
	_play(&"Idle")


## Moves along the navigation path toward its target; true on arrival.
func _step_along_path(delta: float) -> bool:
	if _agent.is_navigation_finished():
		return true
	var next := _agent.get_next_path_position()
	var flat := Vector3(next.x - global_position.x, 0.0, next.z - global_position.z)
	var speed := CHILD_SPEED if kind == "child" else WALK_SPEED
	if flat.length() > 0.02:
		var direction := flat.normalized()
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
		var yaw := atan2(-direction.x, -direction.z)
		rotation.y = lerp_angle(rotation.y, yaw, clampf(TURN_SPEED * 1.6 * delta, 0.0, 1.0))
	_play(&"Walk", speed / WALK_CLIP_SPEED)
	move_and_slide()
	# Blocked for a while (a prop in the way): give the destination up.
	_stuck_time += delta
	if _stuck_time > 1.5:
		if global_position.distance_to(_last_position) < 0.15:
			return true
		_last_position = global_position
		_stuck_time = 0.0
	return false


func _hero_distance() -> float:
	if _hero == null:
		return INF
	return global_position.distance_to(_hero.global_position)


func _face_toward(point: Vector3, delta: float) -> void:
	var flat := point - global_position
	if Vector2(flat.x, flat.z).length() < 0.05:
		return
	var yaw := atan2(-flat.x, -flat.z)
	rotation.y = lerp_angle(rotation.y, yaw, clampf(TURN_SPEED * delta, 0.0, 1.0))


func _play(clip: StringName, speed: float = 1.0) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	if _anim.current_animation == String(clip):
		_anim.speed_scale = speed
		return
	_anim.play(clip, BLEND, speed)


func _play_once(clip: StringName) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	_one_shot = true
	_anim.play(clip, BLEND)


func _on_animation_finished(clip: StringName) -> void:
	if clip in [&"Action", &"Wave", &"Hit"]:
		_one_shot = false
		if _state == &"chat":
			_play(&"Talk")
		else:
			_play(&"Idle")


## Clip "Wave": the Idle clip with the right arm raised and the forearm waving.
## The arm is turned in the skeleton space about the forward axis (the models face
## +Z), so it works whatever the bone axes are; the direction is the one that lifts
## the hand.
func _build_wave() -> void:
	if _skeleton == null or not _anim.has_animation(&"Idle") or _anim.has_animation(&"Wave"):
		return
	var idle := _anim.get_animation(&"Idle")
	if idle.get_track_count() == 0:
		return
	var upper := _skeleton.find_bone("upperarm_R")
	var fore := _skeleton.find_bone("forearm_R")
	if upper < 0 or fore < 0:
		return
	var prefix := String(idle.track_get_path(0)).get_slice(":", 0)
	var wave := idle.duplicate() as Animation
	wave.loop_mode = Animation.LOOP_NONE
	wave.length = WAVE_LENGTH
	var upper_path := NodePath("%s:upperarm_R" % prefix)
	var fore_path := NodePath("%s:forearm_R" % prefix)
	for path in [upper_path, fore_path]:
		var existing := wave.find_track(path, Animation.TYPE_ROTATION_3D)
		if existing >= 0:
			wave.remove_track(existing)

	var parent_global := _global_rest(_skeleton.get_bone_parent(upper))
	var upper_local := _skeleton.get_bone_rest(upper).basis.get_rotation_quaternion()
	var fore_local := _skeleton.get_bone_rest(fore).basis.get_rotation_quaternion()
	var upper_global := parent_global * upper_local
	var fore_global := upper_global * fore_local
	# The elbow is where the forearm starts: which way of turning lifts the hand?
	var arm_direction := _skeleton.get_bone_rest(fore).origin
	arm_direction = upper_global * arm_direction
	var side := 1.0
	var forward := Vector3.BACK
	if (
		(Quaternion(forward, WAVE_RAISE) * arm_direction).y
		< (Quaternion(forward, -WAVE_RAISE) * arm_direction).y
	):
		side = -1.0

	var upper_track := wave.add_track(Animation.TYPE_ROTATION_3D)
	wave.track_set_path(upper_track, upper_path)
	var fore_track := wave.add_track(Animation.TYPE_ROTATION_3D)
	wave.track_set_path(fore_track, fore_path)
	var step := 0.05
	var t := 0.0
	while t <= WAVE_LENGTH + 0.001:
		var raise := _wave_raise(t)
		var up := Quaternion(forward, side * WAVE_RAISE * raise)
		var sway := Quaternion(
			forward, side * (WAVE_RAISE * raise + WAVE_SWAY * raise * sin(t * 13.0))
		)
		var upper_new := parent_global.inverse() * up * parent_global * upper_local
		var fore_new := (up * upper_global).inverse() * sway * fore_global
		wave.rotation_track_insert_key(upper_track, t, upper_new)
		wave.rotation_track_insert_key(fore_track, t, fore_new)
		t += step
	_anim.get_animation_library(&"").add_animation(&"Wave", wave)


## 0 -> 1 -> 0: the arm goes up fast, stays, comes down.
func _wave_raise(t: float) -> float:
	return smoothstep(0.0, 0.4, t) * (1.0 - smoothstep(WAVE_LENGTH - 0.5, WAVE_LENGTH, t))


func _global_rest(bone: int) -> Quaternion:
	var result := Quaternion.IDENTITY
	while bone >= 0:
		result = _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion() * result
		bone = _skeleton.get_bone_parent(bone)
	return result
