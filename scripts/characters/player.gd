extends CharacterBody3D
## Third-person controller for the chosen hero: run, jump, dash, one-shot actions,
## orbit camera. Movement runs in _physics_process; input is buffered in
## _unhandled_input so a press between two physics ticks is not lost.

@export var walk_speed: float = 4.5
@export var ground_accel: float = 40.0
@export var air_accel: float = 10.0
@export var jump_velocity: float = 6.0
@export var dash_speed: float = 12.0
@export var dash_duration: float = 0.2
@export var turn_speed: float = 12.0
@export var mouse_sensitivity: float = 0.003
@export var respawn_height: float = -10.0
@export var camera_offset: Vector3 = Vector3(0.0, 1.4, 0.0)

var _hero: Node3D
var _spawn_position: Vector3
var _yaw: float = 0.0
var _pitch: float = -0.2
var _jump_requested := false
var _dash_requested := false
var _action_requested := false
var _hit_requested := false
var _dash_time_left := 0.0
var _dash_direction := Vector3.ZERO

@onready var _visual_root: Node3D = $Visual
@onready var _camera_pivot: Node3D = $CameraPivot


func _ready() -> void:
	_spawn_position = global_position
	_load_hero()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _load_hero() -> void:
	var packed := load(Game.selected_hero_path()) as PackedScene
	if packed == null:
		push_error("player: cannot load hero scene %s" % Game.selected_hero_path())
		return
	_hero = packed.instantiate() as Node3D
	_visual_root.add_child(_hero)


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= motion.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - motion.relative.y * mouse_sensitivity, -1.0, 0.3)
		return

	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return

	if event.is_action_pressed("jump"):
		_jump_requested = true
	elif event.is_action_pressed("dodge"):
		_dash_requested = true
	elif event.is_action_pressed("action"):
		_action_requested = true

	# Debug key for animation work: H plays the Hit reaction.
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_H:
		_hit_requested = true

	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_M:
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func _physics_process(delta: float) -> void:
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	if not is_on_floor():
		velocity.y -= gravity * delta

	if _jump_requested and is_on_floor():
		velocity.y = jump_velocity
	_jump_requested = false

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Basis(Vector3.UP, _yaw) * Vector3(input.x, 0.0, input.y)
	if direction.length() > 1.0:
		direction = direction.normalized()

	if _dash_requested and is_on_floor() and _dash_time_left <= 0.0:
		_dash_time_left = dash_duration
		_dash_direction = direction if direction.length() > 0.1 else -transform.basis.z
		_dash_direction.y = 0.0
		_dash_direction = _dash_direction.normalized()
		_hero_call("play_one_shot", &"Action")
	_dash_requested = false

	if _dash_time_left > 0.0:
		_dash_time_left -= delta
		velocity.x = _dash_direction.x * dash_speed
		velocity.z = _dash_direction.z * dash_speed
	else:
		var target := direction * walk_speed
		var accel := ground_accel if is_on_floor() else air_accel
		velocity.x = move_toward(velocity.x, target.x, accel * delta)
		velocity.z = move_toward(velocity.z, target.z, accel * delta)

	move_and_slide()

	var horizontal := Vector2(velocity.x, velocity.z)
	var moving := is_on_floor() and horizontal.length() > 0.1
	if moving:
		var facing := atan2(-velocity.x, -velocity.z)
		rotation.y = lerp_angle(rotation.y, facing, turn_speed * delta)
	_hero_call("set_moving", moving)

	if _action_requested:
		_action_requested = false
		_hero_call("play_one_shot", &"Action")
	if _hit_requested:
		_hit_requested = false
		_hero_call("play_one_shot", &"Hit")

	if global_position.y < respawn_height:
		global_position = _spawn_position
		velocity = Vector3.ZERO


func _process(_delta: float) -> void:
	_camera_pivot.global_position = global_position + camera_offset
	_camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)


func _hero_call(method: StringName, argument: Variant) -> void:
	if _hero != null and _hero.has_method(method):
		_hero.call(method, argument)
