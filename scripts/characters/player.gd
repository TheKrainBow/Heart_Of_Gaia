extends CharacterBody3D
## Third-person shooter controller for the chosen hero: walk, sprint (Shift), jump,
## dash, aim (right click, held) and the hero's primary action (left click).
## In the air the move keys steer Quake / Counter-Strike style (air strafe) and the
## hero faces the camera direction; Space again jumps once more, the hero's own
## move off a ring of air under the feet. Ledges up to step_height are climbed by
## walking into them (stairs); the mouse wheel zooms the camera. Speed lines
## stream past the hero in the flight after an air jump that asks for them (the
## Gardien's leap). The Archer's arrows fly toward the point under the reticle.
## Over-the-shoulder camera: the hero stands left of the screen centre, where the
## reticle is. While aiming the hero faces the camera direction and walks slower.
## Movement runs in _physics_process; input is buffered in _unhandled_input so a
## press between two physics ticks is not lost.

const AirRing := preload("res://scripts/vfx/air_ring.gd")
const SpeedLines := preload("res://scripts/vfx/speed_lines.gd")
const Arrow := preload("res://scripts/combat/arrow.gd")
const PauseMenu := preload("res://scripts/ui/pause_menu.gd")
const NpcInteraction := preload("res://scripts/ui/npc_interaction.gd")

## Push (m/s) the hero takes from a strike, and how long (s) the red flash lasts.
const HIT_PUSH := 5.0
const HIT_FLASH_TIME := 0.5
const DebugOverlay := preload("res://scripts/ui/debug_overlay.gd")
const RemotePlayers := preload("res://scripts/net/remote_players.gd")
const TeamHealth := preload("res://scripts/ui/team_health.gd")

@export var walk_speed: float = 5.5
@export var sprint_speed: float = 9.0
@export var aim_speed: float = 3.2
@export var ground_accel: float = 40.0
## Air control: speed gained per second along the wished direction, in multiples of
## the move speed. The rest of the velocity is kept, so strafing while turning the
## camera curves the jump; the horizontal speed never grows past the larger of the
## speed in hand and the move speed.
@export var air_accel: float = 4.0
@export var jump_velocity: float = 6.0
## Air jump (Space again in the air): the hero's own move (flip, leap, spin) off a
## ring of air formed under the feet. Its vertical speed replaces the current one,
## even when falling. Speeds come from the hero (air_jump_speeds()); this one is
## used only for a hero without them.
@export var air_jumps: int = 1
@export var air_jump_velocity: float = 6.5
## After an air jump with speed lines, they show while the horizontal speed is
## above this (m/s), until landing.
@export var speed_lines_min_speed: float = 5.0
## Arrow speed (m/s) and the farthest point it aims at when nothing is under the
## reticle (metres).
@export var arrow_speed: float = 55.0
@export var arrow_range: float = 150.0
@export var dash_speed: float = 12.0
@export var dash_duration: float = 0.2
@export var turn_speed: float = 12.0
@export var aim_turn_speed: float = 20.0
@export var mouse_sensitivity: float = 0.003
@export var respawn_height: float = -10.0

## Distance between the spawn points of the players of a room (metres).
@export var spawn_spacing: float = 1.8

@export_group("Sound")
## Ground distance between two footsteps (metres), walking and sprinting.
@export var step_length: float = 2.1
@export var sprint_step_length: float = 2.7
## Fall speed (m/s) from which landing makes a sound.
@export var landing_min_speed: float = 3.0

@export_group("Camera")
## Height of the camera pivot above the body centre (which is 0.9 m above the feet).
@export var camera_height: float = 0.85
@export var aim_camera_height: float = 1.05
## Sideways offset of the camera (metres, to the right of the hero).
@export var shoulder_offset: float = 1.0
@export var aim_shoulder_offset: float = 1.0
@export var camera_distance: float = 3.2
@export var aim_camera_distance: float = 2.4
@export var camera_fov: float = 65.0
@export var aim_camera_fov: float = 55.0
## Camera move between the normal and aiming framings, in seconds.
@export var camera_aim_time: float = 0.18
@export var min_pitch: float = -1.1
@export var max_pitch: float = 0.9
## Mouse wheel zoom of the normal framing (the aiming framing does not change).
@export var min_camera_distance: float = 1.8
@export var max_camera_distance: float = 9.0
@export var zoom_step: float = 0.6
## How fast the camera reaches the zoom distance, 1/s.
@export var zoom_smoothing: float = 12.0

@export_group("Stairs")
## Highest ledge climbed just by walking into it (metres). Also the distance the
## body sticks to the ground when walking down.
@export var step_height: float = 0.55
## How fast the hero and camera catch up with the body after a step, 1/s.
@export var step_smoothing: float = 14.0

var _hero: Node3D
var _spawn_position: Vector3
var _yaw: float = 0.0
var _pitch: float = -0.15
var _aiming := false
## 0 = normal camera framing, 1 = aiming framing.
var _camera_aim_blend := 0.0
var _jump_requested := false
var _air_jumps_left := 0
## Set on the tick of an air jump, handled after the move (hero flip, air ring).
var _air_jumped := false
var _speed_lines: CPUParticles3D
## True from an air jump with speed lines until landing.
var _speed_lines_flight := false
## Arrows released by the hero, launched at the next physics tick.
var _arrows_pending := 0
var _dash_requested := false
var _action_requested := false
var _primary_requested := false
var _hit_requested := false
var _team_health: CanvasLayer
var _dash_time_left := 0.0
var _dash_direction := Vector3.ZERO
var _zoom_target := 0.0
var _zoom := 0.0
## Vertical offset of the visual and the camera from the body, eased to 0 after a step.
var _step_offset := 0.0
var _visual_base_y := 0.0
## Radius of the body capsule: how far past a ledge's edge the step-up probes.
var _body_radius := 0.35
## Ground distance walked since the last footstep, and the vertical speed before the move.
var _step_travel := 0.0
var _fall_speed := 0.0

@onready var _visual_root: Node3D = $Visual
@onready var _camera_pivot: Node3D = $CameraPivot
@onready var _spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var _camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var _reticle: Control = $HUD/Reticle


func _ready() -> void:
	if Net.in_room():
		# Spread the players of the room around the spawn point.
		global_position.x += (Net.my_slot() - 1) * spawn_spacing
	_spawn_position = global_position
	_yaw = rotation.y
	_spring_arm.add_excluded_object(get_rid())
	# Only the ground stops the camera (layer 4): decor between it and the hero fades out.
	_spring_arm.collision_mask = 8
	_spring_arm.position = Vector3(shoulder_offset, 0.0, 0.0)
	_spring_arm.spring_length = camera_distance
	_zoom_target = camera_distance
	_zoom = camera_distance
	_visual_base_y = _visual_root.position.y
	floor_snap_length = step_height
	var capsule := ($CollisionShape3D as CollisionShape3D).shape as CapsuleShape3D
	if capsule != null:
		_body_radius = capsule.radius
	_camera.fov = camera_fov
	_reticle.visible = false
	_load_hero()
	_speed_lines = SpeedLines.new()
	add_child(_speed_lines)
	add_to_group(&"player")
	add_child(PauseMenu.new())
	add_child(NpcInteraction.new())
	add_child(DebugOverlay.new())
	_team_health = TeamHealth.new()
	add_child(_team_health)
	if Net.in_room():
		add_child(RemotePlayers.new())
	Conductor.start()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	Conductor.stop()


func _load_hero() -> void:
	var packed := load(Game.selected_hero_path()) as PackedScene
	if packed == null:
		push_error("player: cannot load hero scene %s" % Game.selected_hero_path())
		return
	_hero = packed.instantiate() as Node3D
	_visual_root.add_child(_hero)
	if _hero.has_signal("arrow_released"):
		_hero.connect("arrow_released", _on_arrow_released)
	if _hero.has_signal("arrow_nocked"):
		_hero.connect("arrow_nocked", func() -> void: Audio.play(&"nock", -4.0))
	if _hero.has_signal("drum_hit"):
		_hero.connect("drum_hit", func() -> void: Audio.play(&"drum_hit"))
	if _hero.has_signal("parry_started"):
		_hero.connect("parry_started", _on_parry_started)
	if _hero.has_signal("guard_raised"):
		_hero.connect("guard_raised", func() -> void: Audio.play(&"block"))


## An enemy strikes the hero (no health yet): the Hit reaction, a push away from the
## attacker and a red flash of the screen.
func take_hit(from: Vector3) -> void:
	if not Net.in_room():
		# Alone, the player counts the hearts; online the server does (set_team_health).
		_team_health.lose()
	_hit_requested = true
	var away := global_position - from
	away.y = 0.0
	if away.length() > 0.01:
		velocity.x += away.normalized().x * HIT_PUSH
		velocity.z += away.normalized().z * HIT_PUSH
	Audio.play(&"land", -2.0)
	var flash := ColorRect.new()
	flash.color = Color(0.8, 0.05, 0.05, 0.45)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = 44
	layer.add_child(flash)
	add_child(layer)
	var tween := create_tween()
	tween.tween_property(flash, "color:a", 0.0, HIT_FLASH_TIME)
	tween.tween_callback(layer.queue_free)


## The Gardien takes most of the aggro of the enemies.
func is_gardien() -> bool:
	return _hero != null and _hero.has_signal("parry_started")


## The hearts the team has left (online, what the server says).
func set_team_health(value: int) -> void:
	_team_health.set_health(value)


func team_health() -> int:
	return _team_health.health


## The hero node (Gardien, Archer or Barde) the player plays.
func hero() -> Node3D:
	return _hero


## The Gardien starts a parry: online, the server judges it against the strikes of the knights.
func _on_parry_started() -> void:
	if Net.in_room():
		Net.send_parry()


## The bow lets go: the arrow will fly at the next physics step, but what counts for the
## enemies is this moment.
func _on_arrow_released() -> void:
	_arrows_pending += 1
	var origin := _camera.global_position
	var direction := -_camera.global_basis.z
	if Net.in_room():
		# The knights live on the server: it settles the shot.
		Net.send_shot(origin, direction)
	else:
		get_tree().call_group(&"enemy", "shot_at", origin, direction)


func _unhandled_input(event: InputEvent) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var motion := event as InputEventMouseMotion
	if motion != null and captured:
		_yaw -= motion.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - motion.relative.y * mouse_sensitivity, min_pitch, max_pitch)
		return

	# A click on the freed mouse only captures it again.
	var button := event as InputEventMouseButton
	if (
		button != null
		and button.pressed
		and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
	):
		var out := 1.0 if button.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0
		_zoom_target = clampf(
			_zoom_target + out * zoom_step, min_camera_distance, max_camera_distance
		)
		return
	if button != null and button.pressed and not captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("jump"):
		_jump_requested = true
	elif event.is_action_pressed("dodge"):
		_dash_requested = true
	elif event.is_action_pressed("action"):
		_action_requested = true
	elif event.is_action_pressed("primary") and captured:
		_primary_requested = true
	elif event.is_action_pressed("sprint") and _aiming:
		pass  # TODO(lock-on): Gardien and Barde lock the target under the reticle.

	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	# Debug key for animation work: H plays the Hit reaction.
	if key.physical_keycode == KEY_H:
		_hit_requested = true
	elif key.physical_keycode == KEY_M:
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func _physics_process(delta: float) -> void:
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	if not is_on_floor():
		velocity.y -= gravity * delta

	_aiming = (Input.is_action_pressed("aim") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Basis(Vector3.UP, _yaw) * Vector3(input.x, 0.0, input.y)
	if direction.length() > 1.0:
		direction = direction.normalized()
	# Shift is the lock-on key while aiming (TODO), so no sprint then.
	var sprinting := Input.is_action_pressed("sprint") and not _aiming and direction.length() > 0.1
	var speed := walk_speed
	if _aiming:
		speed = aim_speed
	elif sprinting:
		speed = sprint_speed
	speed *= _hero_scale()

	if is_on_floor():
		_air_jumps_left = air_jumps
	if _jump_requested:
		if is_on_floor():
			velocity.y = jump_velocity
			Audio.play(&"jump", -4.0)
		elif _air_jumps_left > 0:
			_air_jump(direction, speed)
	_jump_requested = false

	if _dash_requested and is_on_floor() and _dash_time_left <= 0.0:
		_dash_time_left = dash_duration
		_dash_direction = direction if direction.length() > 0.1 else -transform.basis.z
		_dash_direction.y = 0.0
		_dash_direction = _dash_direction.normalized()
		_one_shot(&"Action")
	_dash_requested = false

	if _dash_time_left > 0.0:
		_dash_time_left -= delta
		velocity.x = _dash_direction.x * dash_speed
		velocity.z = _dash_direction.z * dash_speed
	elif is_on_floor():
		var target := direction * speed
		velocity.x = move_toward(velocity.x, target.x, ground_accel * delta)
		velocity.z = move_toward(velocity.z, target.z, ground_accel * delta)
	else:
		_air_move(direction, speed, delta)

	_fall_speed = velocity.y
	var was_on_floor := is_on_floor()
	var height_before := global_position.y
	var climbed := _step_up(delta)
	move_and_slide()
	if climbed > 0.0:
		_step_offset -= climbed
	elif was_on_floor and is_on_floor():
		# Snapped down a step: ease the visual down instead of popping.
		var drop := global_position.y - height_before
		if drop < -0.08:
			_step_offset -= drop
	_update_facing(delta, direction.length() > 0.1)
	_update_sounds(delta, was_on_floor, sprinting)
	RenderingServer.global_shader_parameter_set(&"player_position", global_position)
	_update_hero(sprinting)
	_send_state(sprinting)

	if global_position.y < respawn_height:
		global_position = _spawn_position
		velocity = Vector3.ZERO


func _process(delta: float) -> void:
	_step_offset *= exp(-step_smoothing * delta)
	_visual_root.position.y = _visual_base_y + _step_offset
	_zoom = lerpf(_zoom, _zoom_target, 1.0 - exp(-zoom_smoothing * delta))
	_camera_aim_blend = move_toward(
		_camera_aim_blend, 1.0 if _aiming else 0.0, delta / maxf(camera_aim_time, 0.01)
	)
	var t := smoothstep(0.0, 1.0, _camera_aim_blend)
	var height := lerpf(camera_height, aim_camera_height, t)
	_camera_pivot.global_position = global_position + Vector3(0.0, height + _step_offset, 0.0)
	_camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	_spring_arm.position.x = lerpf(shoulder_offset, aim_shoulder_offset, t)
	_spring_arm.spring_length = lerpf(_zoom, aim_camera_distance, t)
	_camera.fov = lerpf(camera_fov, aim_camera_fov, t)
	_reticle.visible = _aiming


## Aiming, or steering in the air: face where the camera looks. Otherwise: face
## the direction of travel.
func _update_facing(delta: float, steering: bool) -> void:
	var horizontal := Vector2(velocity.x, velocity.z)
	if _aiming or (steering and not is_on_floor()):
		rotation.y = lerp_angle(rotation.y, _yaw, clampf(aim_turn_speed * delta, 0.0, 1.0))
	elif is_on_floor() and horizontal.length() > 0.1:
		var facing := atan2(-velocity.x, -velocity.z)
		rotation.y = lerp_angle(rotation.y, facing, clampf(turn_speed * delta, 0.0, 1.0))


## Second jump in the air, with the hero's speeds (see air_jump_speeds()). Holding
## a move key turns the horizontal momentum toward it (keeping its speed, or the
## move speed if faster): the air ring is a new push-off. The hero's forward speed
## is then added along the move keys, or along the facing without them.
func _air_jump(direction: Vector3, speed: float) -> void:
	_air_jumps_left -= 1
	_air_jumped = true
	Audio.play(&"air_jump", -3.0)
	var speeds := Vector2(0.0, air_jump_velocity)
	if _hero != null and _hero.has_method("air_jump_speeds"):
		speeds = _hero.air_jump_speeds()
	velocity.y = speeds.y
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var forward := -global_transform.basis.z
	if direction.length() > 0.1:
		forward = direction.normalized()
		horizontal = forward * maxf(horizontal.length(), speed)
	horizontal += Vector3(forward.x, 0.0, forward.z).normalized() * speeds.x
	velocity.x = horizontal.x
	velocity.z = horizontal.z


## Quake-style air acceleration: adds speed along the wished direction until the
## velocity's share along it reaches the move speed, without braking the rest.
func _air_move(direction: Vector3, speed: float, delta: float) -> void:
	if direction.length() < 0.01:
		return
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var cap := maxf(horizontal.length(), speed)
	var wish := direction.normalized()
	var wish_speed := speed * direction.length()
	var missing := wish_speed - horizontal.dot(wish)
	if missing <= 0.0:
		return
	horizontal += wish * minf(air_accel * wish_speed * delta, missing)
	horizontal = horizontal.limit_length(cap)
	velocity.x = horizontal.x
	velocity.z = horizontal.z


## Walking into a ledge no higher than step_height lifts the body onto it, so the
## next move_and_slide carries on over the top. Returns the height climbed.
func _step_up(delta: float) -> float:
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if not is_on_floor() or velocity.y > 0.0 or motion.length() < 0.001:
		return 0.0
	var start := global_transform
	var hit := PhysicsTestMotionResult3D.new()
	if not _test_motion(start, motion, hit) or not _hits_wall(hit):
		return 0.0
	# Up, forward over the ledge, then down onto it. The probe goes one body radius
	# forward so the round bottom of the capsule lands on the top, not on the edge.
	var up := Vector3.UP * step_height
	if _test_motion(start, up, hit):
		up = hit.get_travel()
	var raised := start.translated(up)
	var forward := motion.normalized() * maxf(motion.length(), _body_radius)
	if _test_motion(raised, forward, hit):
		return 0.0  # Still blocked up there: a wall, not a step.
	var over := raised.translated(forward)
	if not _test_motion(over, -up, hit) or _hits_wall(hit):
		return 0.0
	var height := over.origin.y + hit.get_travel().y - start.origin.y
	if height <= 0.01:
		return 0.0
	global_position.y += height
	return height


func _test_motion(from: Transform3D, motion: Vector3, result: PhysicsTestMotionResult3D) -> bool:
	var parameters := PhysicsTestMotionParameters3D.new()
	parameters.from = from
	parameters.motion = motion
	parameters.margin = safe_margin
	return PhysicsServer3D.body_test_motion(get_rid(), parameters, result)


## True if one of the contacts is too steep to walk on. The floor under the body
## is often among the contacts, so all of them are checked.
func _hits_wall(hit: PhysicsTestMotionResult3D) -> bool:
	for i in hit.get_collision_count():
		if hit.get_collision_normal(i).angle_to(Vector3.UP) > floor_max_angle + 0.01:
			return true
	return false


func _update_hero(sprinting: bool) -> void:
	var horizontal := Vector2(velocity.x, velocity.z)
	var ground_speed := horizontal.length() if is_on_floor() else 0.0
	var forward := -global_transform.basis.z
	var backwards := horizontal.dot(Vector2(forward.x, forward.z)) < -0.3 * horizontal.length()
	_hero_call("set_locomotion", [ground_speed, sprinting, _aiming and backwards])
	_hero_call("set_airborne", [not is_on_floor(), velocity.y, horizontal.length()])
	_hero_call("set_aiming", [_aiming])
	_hero_call("set_aim_pitch", [_pitch])
	if _air_jumped:
		_air_jumped = false
		_hero_call("air_jump", [])
		Net.send_event("air_jump")
		_speed_lines_flight = _hero != null and _hero.get("air_jump_speed_lines") == true
		var ring := AirRing.new()
		# Under the feet now (after this tick's move), then moving along with them.
		ring.carry_velocity = Vector3(velocity.x, 0.0, velocity.z)
		get_parent().add_child(ring)
		ring.global_position = global_position + Vector3(0.0, _visual_base_y, 0.0)
	_update_speed_lines()

	while _arrows_pending > 0:
		_arrows_pending -= 1
		_launch_arrow()

	if _primary_requested:
		_primary_requested = false
		_hero_call("primary_action", [])
		Net.send_event("primary")
	if _action_requested:
		_action_requested = false
		_one_shot(&"Action")
	if _hit_requested:
		_hit_requested = false
		_one_shot(&"Hit")


## Footsteps while running on the ground, and the thud of a landing.
func _update_sounds(delta: float, was_on_floor: bool, sprinting: bool) -> void:
	if is_on_floor() and not was_on_floor and _fall_speed < -landing_min_speed:
		Audio.play(&"land", clampf(-14.0 + absf(_fall_speed), -10.0, -2.0))
		_step_travel = 0.0
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	if not is_on_floor() or ground_speed < 0.5:
		# The first step comes quickly after starting to move.
		_step_travel = step_length * 0.6
		return
	_step_travel += ground_speed * delta
	var stride := sprint_step_length if sprinting else step_length
	if _step_travel >= stride:
		_step_travel = fmod(_step_travel, stride)
		Audio.play(&"step", -5.0 if sprinting else -9.0)


## Speed lines in the flight after a leap: around the body, a little ahead of it,
## streaming back along the horizontal velocity.
func _update_speed_lines() -> void:
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if is_on_floor():
		_speed_lines_flight = false
	var show := _speed_lines_flight and horizontal.length() > speed_lines_min_speed
	_speed_lines.emitting = show
	if show:
		var ahead := horizontal.normalized()
		_speed_lines.global_basis = Basis.looking_at(ahead)
		_speed_lines.global_position = global_position + ahead * 0.4 + Vector3.UP * 0.1


## Arrow from the hero's bow toward the point under the reticle (the first thing
## the camera's centre ray hits, or arrow_range ahead).
func _launch_arrow() -> void:
	var origin: Vector3 = global_position + Vector3.UP * 0.5
	if _hero != null and _hero.has_method("arrow_origin"):
		origin = _hero.arrow_origin()
	var from := _camera.global_position
	var forward := -_camera.global_basis.z
	var target := from + forward * arrow_range
	var query := PhysicsRayQueryParameters3D.create(from, target, 0xFFFFFFFF, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		target = hit["position"]
	# A target behind the bow (a wall between camera and hero): shoot straight ahead.
	if (target - origin).dot(forward) < 0.5:
		target = origin + forward * arrow_range
	Audio.play(&"bow", -2.0)
	var arrow := Arrow.new()
	arrow.exclude = [get_rid()]
	arrow.velocity = Arrow.launch_velocity(origin, target, arrow_speed, arrow.gravity)
	Net.send_event("arrow", [origin, arrow.velocity])
	get_parent().add_child(arrow)
	arrow.global_position = origin


## Plays a full-body one-shot (Action, Hit) on the hero, here and on the other players' screens.
func _one_shot(anim_name: StringName) -> void:
	_hero_call("play_one_shot", [anim_name])
	Net.send_event("one_shot", String(anim_name))


## Tells the room where we are and how we move (Net sends at most 20 times a second).
func _send_state(sprinting: bool) -> void:
	if not Net.in_room():
		return
	var horizontal := Vector2(velocity.x, velocity.z)
	var forward := -global_transform.basis.z
	var flags := 0
	if sprinting:
		flags |= Net.FLAG_SPRINTING
	if _aiming:
		flags |= Net.FLAG_AIMING
	if _aiming and horizontal.dot(Vector2(forward.x, forward.z)) < -0.3 * horizontal.length():
		flags |= Net.FLAG_BACKWARDS
	if is_on_floor():
		flags |= Net.FLAG_ON_FLOOR
	Net.send_state(global_position, velocity, rotation.y, _pitch, flags)


## Move speed factor asked by the hero (1 when it has none).
func _hero_scale() -> float:
	if _hero != null and _hero.has_method("move_speed_scale"):
		return _hero.move_speed_scale()
	return 1.0


func _hero_call(method: StringName, arguments: Array) -> void:
	if _hero != null and _hero.has_method(method):
		_hero.callv(method, arguments)
