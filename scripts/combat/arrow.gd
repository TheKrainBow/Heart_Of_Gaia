extends Node3D
## Arrow shot by the Archer. Flies in a straight line (gravity can be set), tested each physics
## tick by a ray from its last position, and sticks into what it hits: the tip
## sinks in, the arrow stays at the angle it arrived, and it follows the body it
## hit (reparented to it). Freed after stuck_lifetime, or max_flight_time without
## hitting anything.
## The model is built in code: origin at the tip, pointing along -Z.

signal stuck(collider: Object)

## Downward acceleration (m/s²): none, the arrow flies straight where it was aimed.
@export var gravity: float = 0.0
@export var penetration: float = 0.12
@export var max_flight_time: float = 5.0
@export var stuck_lifetime: float = 30.0
@export var collision_mask: int = 0xFFFFFFFF

var velocity := Vector3.ZERO
## Bodies the arrow passes through (the shooter).
var exclude: Array[RID] = []

var _age := 0.0
var _stuck := false


## Velocity of an arrow leaving from at speed (m/s) that passes exactly through
## target, with gravity as above.
static func launch_velocity(from: Vector3, target: Vector3, speed: float, down: float) -> Vector3:
	var travel := target - from
	var time := maxf(travel.length() / speed, 0.01)
	return travel / time + Vector3.UP * 0.5 * down * time


func _ready() -> void:
	_build_model()
	_face_velocity()


func is_stuck() -> bool:
	return _stuck


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > max_flight_time:
		queue_free()
		return
	var from := global_position
	var next := velocity * delta
	velocity += Vector3.DOWN * gravity * delta
	var query := PhysicsRayQueryParameters3D.create(from, from + next, collision_mask, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = from + next
		_face_velocity()
		return
	_stick(hit)


func _stick(hit: Dictionary) -> void:
	_stuck = true
	set_physics_process(false)
	var direction := velocity.normalized()
	global_position = (hit["position"] as Vector3) + direction * penetration
	_face_velocity()
	var collider := hit["collider"] as Node
	if collider != null:
		reparent(collider, true)
	get_tree().create_timer(stuck_lifetime, false).timeout.connect(queue_free)
	# Looked up by path: the script is also loaded where the autoloads do not exist (tests).
	var audio := get_node_or_null("/root/Audio")
	if audio != null:
		audio.play_at(&"arrow_impact", global_position, -4.0)
	stuck.emit(collider)


func _face_velocity() -> void:
	if velocity.length_squared() < 1e-6:
		return
	var up := Vector3.UP if absf(velocity.normalized().y) < 0.99 else Vector3.FORWARD
	global_basis = Basis.looking_at(velocity, up)


func _build_model() -> void:
	var wood := _material(Color(0.45, 0.31, 0.18))
	var stone := _material(Color(0.62, 0.64, 0.58))
	var leaf := _material(Color(0.36, 0.6, 0.3))
	# Cylinders run along Y: turned so that +Y points to -Z (the tip).
	var to_front := Basis(Vector3.RIGHT, -PI / 2.0)

	var head := CylinderMesh.new()
	head.top_radius = 0.0
	head.bottom_radius = 0.018
	head.height = 0.07
	head.radial_segments = 6
	head.rings = 1
	_add_part(head, stone, Transform3D(to_front, Vector3(0.0, 0.0, 0.035)))

	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.006
	shaft.bottom_radius = 0.006
	shaft.height = 0.68
	shaft.radial_segments = 6
	shaft.rings = 1
	_add_part(shaft, wood, Transform3D(to_front, Vector3(0.0, 0.0, 0.07 + 0.34)))

	# Two crossed leaf vanes at the back.
	var vane := BoxMesh.new()
	vane.size = Vector3(0.002, 0.045, 0.13)
	for i in 2:
		var roll := Basis(Vector3.BACK, i * PI / 2.0)
		_add_part(vane, leaf, Transform3D(roll, Vector3(0.0, 0.0, 0.66)))


func _add_part(mesh: Mesh, material: Material, local: Transform3D) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.transform = local
	add_child(part)


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	return material
