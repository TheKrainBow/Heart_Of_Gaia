extends Node3D
## Another player's hero in the village: a puppet moved by the state packets of that
## player (Net.state_received), not simulated. It sits where the player's body is
## (origin 0.9 m above the feet, like player.tscn), smooths the packets, and feeds
## the hero's animations the same calls the local player makes.

const AirRing := preload("res://scripts/vfx/air_ring.gd")
const Arrow := preload("res://scripts/combat/arrow.gd")

## How fast the puppet catches up with the last packet, 1/s.
@export var smoothing: float = 18.0
## Longest time (s) the last known velocity is extrapolated for.
@export var max_extrapolation: float = 0.15
@export var arrow_speed_limit: float = 200.0

var peer_id := 0
var player_name := ""
var hero_name := ""

var _hero: Node3D
var _target_position := Vector3.ZERO
var _velocity := Vector3.ZERO
var _yaw := 0.0
var _flags := 0
var _age := 0.0
var _has_state := false


func setup(id: int, display_name: String, hero: String) -> void:
	peer_id = id
	player_name = display_name
	hero_name = hero
	name = "Remote%d" % id


func _ready() -> void:
	var visual_root := Node3D.new()
	visual_root.name = "Visual"
	visual_root.position = Vector3(0.0, -0.9, 0.0)
	add_child(visual_root)
	var packed := (
		load(Game.HERO_SCENES.get(hero_name, Game.HERO_SCENES[Game.DEFAULT_HERO])) as PackedScene
	)
	_hero = packed.instantiate() as Node3D
	visual_root.add_child(_hero)
	var plate := Label3D.new()
	plate.text = player_name
	plate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plate.font_size = 48
	plate.pixel_size = 0.0045
	plate.outline_size = 12
	plate.position = Vector3(0.0, 1.25, 0.0)
	plate.no_depth_test = false
	add_child(plate)


func _process(delta: float) -> void:
	if not _has_state:
		return
	_age += delta
	var ahead := _velocity * minf(_age, max_extrapolation)
	var blend := 1.0 - exp(-smoothing * delta)
	global_position = global_position.lerp(_target_position + ahead, blend)
	rotation.y = lerp_angle(rotation.y, _yaw, blend)
	_drive_hero()


## Applies a state packet of the player (see Net.send_state).
func apply_state(
	position_in: Vector3, velocity: Vector3, yaw: float, pitch: float, flags: int
) -> void:
	if not _has_state:
		position = position_in
		rotation.y = yaw
		_has_state = true
	_target_position = position_in
	_velocity = velocity
	_yaw = yaw
	_flags = flags
	_age = 0.0
	if _hero != null:
		_hero.call("set_aim_pitch", pitch)


## Applies an action of the player (see Net.EVENT_KINDS).
func apply_event(kind: String, data: Variant) -> void:
	if _hero == null:
		return
	match kind:
		"air_jump":
			_hero.call("air_jump")
			var ring := AirRing.new()
			ring.carry_velocity = Vector3(_velocity.x, 0.0, _velocity.z)
			get_parent().add_child(ring)
			ring.global_position = global_position + Vector3(0.0, -0.9, 0.0)
		"primary":
			_hero.call("primary_action")
		"one_shot":
			_hero.call("play_one_shot", StringName(str(data)))
		"arrow":
			_spawn_arrow(data)


func _drive_hero() -> void:
	var horizontal := Vector2(_velocity.x, _velocity.z)
	var on_floor := _flags & Net.FLAG_ON_FLOOR != 0
	var aiming := _flags & Net.FLAG_AIMING != 0
	var backwards := _flags & Net.FLAG_BACKWARDS != 0
	_hero.call(
		"set_locomotion",
		horizontal.length() if on_floor else 0.0,
		_flags & Net.FLAG_SPRINTING != 0,
		aiming and backwards
	)
	_hero.call("set_airborne", not on_floor, _velocity.y, horizontal.length())
	_hero.call("set_aiming", aiming)


## data is [origin, velocity] of the arrow. It hits what the shooter's own arrow hits (the
## scenery, the knights, the villagers); the damage is the server's business.
func _spawn_arrow(data: Variant) -> void:
	if not data is Array or (data as Array).size() != 2:
		return
	var origin: Vector3 = data[0]
	var arrow_velocity: Vector3 = (data[1] as Vector3).limit_length(arrow_speed_limit)
	var arrow := Arrow.new()
	arrow.velocity = arrow_velocity
	get_parent().add_child(arrow)
	arrow.global_position = origin
